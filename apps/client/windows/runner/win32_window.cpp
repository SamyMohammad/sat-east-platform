#include "win32_window.h"

#include <dwmapi.h>
#include <flutter_windows.h>

#include <algorithm>

#include "resource.h"

namespace {

/// Window attribute that enables dark mode window decorations.
///
/// Redefined in case the developer's machine has a Windows SDK older than
/// version 10.0.22000.0.
/// See: https://docs.microsoft.com/windows/win32/api/dwmapi/ne-dwmapi-dwmwindowattribute
#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

constexpr const wchar_t kWindowClassName[] = L"FLUTTER_RUNNER_WIN32_WINDOW";

// Smallest client area, in logical pixels (360 is the narrowest layout).
constexpr int kMinClientWidth = 360;
constexpr int kMinClientHeight = 640;
constexpr wchar_t kPlacementValue[] = L"Placement";

struct StoredPlacement {
  RECT normal_bounds;
  LONG maximized;
};

struct TitleBarCheck {
  RECT bounds;
  bool visible = false;
};

/// Registry key for app theme preference.
///
/// A value of 0 indicates apps should use dark mode. A non-zero or missing
/// value indicates apps should use light mode.
constexpr const wchar_t kGetPreferredBrightnessRegKey[] =
  L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize";
constexpr const wchar_t kGetPreferredBrightnessRegValue[] = L"AppsUseLightTheme";

// The number of Win32Window objects that currently exist.
static int g_active_window_count = 0;

using EnableNonClientDpiScaling = BOOL __stdcall(HWND hwnd);

BOOL CALLBACK CheckTitleBar(HMONITOR monitor, HDC, LPRECT, LPARAM data) {
  auto& check = *reinterpret_cast<TitleBarCheck*>(data);
  MONITORINFO info = {sizeof(MONITORINFO)};
  if (!GetMonitorInfo(monitor, &info)) return TRUE;

  const UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  const int frame = GetSystemMetricsForDpi(SM_CYSIZEFRAME, dpi) +
                    GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
  RECT caption = check.bounds;
  caption.left += frame;
  caption.top += frame;
  // Exclude the system buttons at the trailing edge of the title bar.
  caption.right -= MulDiv(144, dpi, 96);
  caption.bottom = std::min<LONG>(
      caption.bottom, caption.top + GetSystemMetricsForDpi(SM_CYCAPTION, dpi));
  RECT visible;
  check.visible = IntersectRect(&visible, &caption, &info.rcWork) &&
                  visible.right - visible.left >= MulDiv(64, dpi, 96) &&
                  visible.bottom - visible.top >= MulDiv(12, dpi, 96);
  return check.visible ? FALSE : TRUE;
}

bool IsValidNormalBounds(const RECT& rect) {
  // Reject corrupt coordinates before doing arithmetic or calling Win32.
  constexpr LONG kCoordinateLimit = 1 << 20;
  constexpr LONG kSizeLimit = 65535;
  return rect.left >= -kCoordinateLimit && rect.top >= -kCoordinateLimit &&
         rect.right <= kCoordinateLimit && rect.bottom <= kCoordinateLimit &&
         rect.left < rect.right && rect.top < rect.bottom &&
         rect.right - rect.left <= kSizeLimit &&
         rect.bottom - rect.top <= kSizeLimit;
}

std::optional<StoredPlacement> ReadPlacement(const std::wstring& key) {
  StoredPlacement placement{};
  DWORD size = sizeof(placement);
  if (RegGetValueW(HKEY_CURRENT_USER, key.c_str(), kPlacementValue,
                   RRF_RT_REG_BINARY, nullptr, &placement, &size) !=
          ERROR_SUCCESS ||
      size != sizeof(placement) ||
      (placement.maximized != 0 && placement.maximized != 1) ||
      !IsValidNormalBounds(placement.normal_bounds)) {
    return std::nullopt;
  }
  TitleBarCheck check{placement.normal_bounds};
  EnumDisplayMonitors(nullptr, nullptr, CheckTitleBar,
                      reinterpret_cast<LPARAM>(&check));
  return check.visible ? std::optional<StoredPlacement>(placement) : std::nullopt;
}

RECT FitBoundsToWorkArea(const RECT& bounds, RECT work, LONG border) {
  // Keep the caption inside the work area and allow the invisible resize
  // border to sit outside the other three edges.
  work.left -= border;
  work.right += border;
  work.bottom += border;
  const LONG width = std::min(bounds.right - bounds.left, work.right - work.left);
  const LONG height = std::min(bounds.bottom - bounds.top, work.bottom - work.top);
  const LONG left = std::clamp(bounds.left, work.left, work.right - width);
  const LONG top = std::clamp(bounds.top, work.top, work.bottom - height);
  return {left, top, left + width, top + height};
}

// Dynamically loads the |EnableNonClientDpiScaling| from the User32 module.
// This API is only needed for PerMonitor V1 awareness mode.
void EnableFullDpiSupportIfAvailable(HWND hwnd) {
  HMODULE user32_module = LoadLibraryA("User32.dll");
  if (!user32_module) {
    return;
  }
  auto enable_non_client_dpi_scaling =
      reinterpret_cast<EnableNonClientDpiScaling*>(
          GetProcAddress(user32_module, "EnableNonClientDpiScaling"));
  if (enable_non_client_dpi_scaling != nullptr) {
    enable_non_client_dpi_scaling(hwnd);
  }
  FreeLibrary(user32_module);
}

}  // namespace

// Manages the Win32Window's window class registration.
class WindowClassRegistrar {
 public:
  ~WindowClassRegistrar() = default;

  // Returns the singleton registrar instance.
  static WindowClassRegistrar* GetInstance() {
    if (!instance_) {
      instance_ = new WindowClassRegistrar();
    }
    return instance_;
  }

  // Returns the name of the window class, registering the class if it hasn't
  // previously been registered.
  const wchar_t* GetWindowClass();

  // Unregisters the window class. Should only be called if there are no
  // instances of the window.
  void UnregisterWindowClass();

 private:
  WindowClassRegistrar() = default;

  static WindowClassRegistrar* instance_;

  bool class_registered_ = false;
};

WindowClassRegistrar* WindowClassRegistrar::instance_ = nullptr;

const wchar_t* WindowClassRegistrar::GetWindowClass() {
  if (!class_registered_) {
    WNDCLASS window_class{};
    window_class.hCursor = LoadCursor(nullptr, IDC_ARROW);
    window_class.lpszClassName = kWindowClassName;
    window_class.style = CS_HREDRAW | CS_VREDRAW;
    window_class.cbClsExtra = 0;
    window_class.cbWndExtra = 0;
    window_class.hInstance = GetModuleHandle(nullptr);
    window_class.hIcon =
        LoadIcon(window_class.hInstance, MAKEINTRESOURCE(IDI_APP_ICON));
    window_class.hbrBackground = 0;
    window_class.lpszMenuName = nullptr;
    window_class.lpfnWndProc = Win32Window::WndProc;
    RegisterClass(&window_class);
    class_registered_ = true;
  }
  return kWindowClassName;
}

void WindowClassRegistrar::UnregisterWindowClass() {
  UnregisterClass(kWindowClassName, nullptr);
  class_registered_ = false;
}

Win32Window::Win32Window() {
  ++g_active_window_count;
}

Win32Window::~Win32Window() {
  --g_active_window_count;
  Destroy();
}

bool Win32Window::Create(const std::wstring& title, const Size& size) {
  Destroy();

  placement_key_ = L"Software\\Elmenshawy\\" + title + L"\\Window";
  shown_ = false;
  RECT bounds;
  if (const auto saved = ReadPlacement(placement_key_)) {
    bounds = saved->normal_bounds;
    const HMONITOR monitor = MonitorFromRect(&bounds, MONITOR_DEFAULTTONEAREST);
    MONITORINFO info = {sizeof(MONITORINFO)};
    if (GetMonitorInfo(monitor, &info)) {
      const UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
      const LONG border = GetSystemMetricsForDpi(SM_CXSIZEFRAME, dpi) +
                          GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
      bounds = FitBoundsToWorkArea(bounds, info.rcWork, border);
    }
    maximized_ = saved->maximized != 0;
  } else {
    const HMONITOR monitor = MonitorFromPoint({0, 0}, MONITOR_DEFAULTTOPRIMARY);
    MONITORINFO info = {sizeof(MONITORINFO)};
    if (!GetMonitorInfo(monitor, &info)) return false;

    const UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
    const RECT& work = info.rcWork;
    const LONG work_width = work.right - work.left;
    const LONG work_height = work.bottom - work.top;
    const LONG width = std::min<LONG>(work_width, MulDiv(size.width, dpi, 96));
    const LONG height = std::min<LONG>(work_height, MulDiv(size.height, dpi, 96));
    const LONG left = work.left + (work_width - width) / 2;
    const LONG top = work.top + (work_height - height) / 2;
    bounds = {left, top, left + width, top + height};
    maximized_ = work_width < MulDiv(1300, dpi, 96) ||
                 work_height < MulDiv(740, dpi, 96);
  }
  const wchar_t* window_class =
      WindowClassRegistrar::GetInstance()->GetWindowClass();
  const bool start_maximized = maximized_;
  HWND window = CreateWindow(
      window_class, title.c_str(), WS_OVERLAPPEDWINDOW, bounds.left, bounds.top,
      bounds.right - bounds.left, bounds.bottom - bounds.top, nullptr, nullptr,
      GetModuleHandle(nullptr), this);

  if (!window) {
    return false;
  }

  maximized_ = start_maximized;
  UpdateTheme(window);

  placement_ready_ = OnCreate();
  return placement_ready_;
}

void Win32Window::Show() {
  if (shown_ || !window_handle_) return;
  shown_ = true;
  const bool maximize = maximized_;
  const int command = maximize ? SW_SHOWMAXIMIZED : SW_SHOWNORMAL;
  ShowWindow(window_handle_, command);
  // A launcher's STARTUPINFO can override the first ShowWindow command.
  if (!IsWindowVisible(window_handle_) || IsIconic(window_handle_) ||
      (IsZoomed(window_handle_) != FALSE) != maximize) {
    ShowWindow(window_handle_, command);
  }
}

// static
LRESULT CALLBACK Win32Window::WndProc(HWND const window,
                                      UINT const message,
                                      WPARAM const wparam,
                                      LPARAM const lparam) noexcept {
  if (message == WM_NCCREATE) {
    auto window_struct = reinterpret_cast<CREATESTRUCT*>(lparam);
    SetWindowLongPtr(window, GWLP_USERDATA,
                     reinterpret_cast<LONG_PTR>(window_struct->lpCreateParams));

    auto that = static_cast<Win32Window*>(window_struct->lpCreateParams);
    EnableFullDpiSupportIfAvailable(window);
    that->window_handle_ = window;
  } else if (Win32Window* that = GetThisFromHandle(window)) {
    return that->MessageHandler(window, message, wparam, lparam);
  }

  return DefWindowProc(window, message, wparam, lparam);
}

LRESULT
Win32Window::MessageHandler(HWND hwnd,
                            UINT const message,
                            WPARAM const wparam,
                            LPARAM const lparam) noexcept {
  switch (message) {
    case WM_DESTROY:
      if (placement_ready_) SavePlacement();
      placement_ready_ = false;
      OnDestroy();
      window_handle_ = nullptr;
      child_content_ = nullptr;
      if (quit_on_close_) {
        PostQuitMessage(0);
      }
      return 0;

    case WM_GETMINMAXINFO: {
      // Smallest supported layout: 360 x 640 logical px of client area. The
      // frame is added at the window's own DPI, so it holds on every monitor.
      const HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
      UINT dpi = GetDpiForWindow(hwnd);
      if (dpi == 0) dpi = FlutterDesktopGetDpiForMonitor(monitor);
      RECT frame = {0, 0, MulDiv(kMinClientWidth, dpi, 96),
                    MulDiv(kMinClientHeight, dpi, 96)};
      AdjustWindowRectExForDpi(
          &frame, static_cast<DWORD>(GetWindowLongPtr(hwnd, GWL_STYLE)), FALSE,
          static_cast<DWORD>(GetWindowLongPtr(hwnd, GWL_EXSTYLE)), dpi);
      auto info = reinterpret_cast<MINMAXINFO*>(lparam);
      info->ptMinTrackSize.x = frame.right - frame.left;
      info->ptMinTrackSize.y = frame.bottom - frame.top;
      MONITORINFO monitor_info = {sizeof(MONITORINFO)};
      if (GetMonitorInfo(monitor, &monitor_info)) {
        const RECT& work = monitor_info.rcWork;
        info->ptMinTrackSize.x =
            std::min(info->ptMinTrackSize.x, work.right - work.left);
        info->ptMinTrackSize.y =
            std::min(info->ptMinTrackSize.y, work.bottom - work.top);
      }
      return 0;
    }

    case WM_DPICHANGED: {
      auto newRectSize = reinterpret_cast<RECT*>(lparam);
      LONG newWidth = newRectSize->right - newRectSize->left;
      LONG newHeight = newRectSize->bottom - newRectSize->top;

      SetWindowPos(hwnd, nullptr, newRectSize->left, newRectSize->top, newWidth,
                   newHeight, SWP_NOZORDER | SWP_NOACTIVATE);

      return 0;
    }
    case WM_SIZE: {
      if (shown_ && (wparam == SIZE_MAXIMIZED || wparam == SIZE_RESTORED)) {
        maximized_ = wparam == SIZE_MAXIMIZED;
      }
      RECT rect = GetClientArea();
      if (child_content_ != nullptr) {
        // Size and position the child window.
        MoveWindow(child_content_, rect.left, rect.top, rect.right - rect.left,
                   rect.bottom - rect.top, TRUE);
      }
      return 0;
    }

    case WM_ACTIVATE:
      if (child_content_ != nullptr) {
        SetFocus(child_content_);
      }
      return 0;

    case WM_DWMCOLORIZATIONCOLORCHANGED:
    case WM_THEMECHANGED:
    case WM_SETTINGCHANGE:
      UpdateTheme(hwnd);
      break;
  }

  return DefWindowProc(hwnd, message, wparam, lparam);
}

void Win32Window::Destroy() {
  if (window_handle_) {
    DestroyWindow(window_handle_);
  }
  if (g_active_window_count == 0) {
    WindowClassRegistrar::GetInstance()->UnregisterWindowClass();
  }
}

Win32Window* Win32Window::GetThisFromHandle(HWND const window) noexcept {
  return reinterpret_cast<Win32Window*>(
      GetWindowLongPtr(window, GWLP_USERDATA));
}

void Win32Window::SetChildContent(HWND content) {
  child_content_ = content;
  SetParent(content, window_handle_);
  RECT frame = GetClientArea();

  MoveWindow(content, frame.left, frame.top, frame.right - frame.left,
             frame.bottom - frame.top, true);

  SetFocus(child_content_);
}

RECT Win32Window::GetClientArea() {
  RECT frame;
  GetClientRect(window_handle_, &frame);
  return frame;
}

HWND Win32Window::GetHandle() {
  return window_handle_;
}

void Win32Window::SetQuitOnClose(bool quit_on_close) {
  quit_on_close_ = quit_on_close;
}

bool Win32Window::OnCreate() {
  // No-op; provided for subclasses.
  return true;
}

void Win32Window::OnDestroy() {
  // No-op; provided for subclasses.
}

bool Win32Window::SetTitleBarDark(std::optional<bool> dark) {
  title_bar_dark_ = dark;
  return UpdateTheme(window_handle_);
}

bool Win32Window::UpdateTheme(HWND window) {
  BOOL enable_dark_mode = FALSE;
  if (title_bar_dark_.has_value()) {
    enable_dark_mode = *title_bar_dark_ ? TRUE : FALSE;
  } else {
    DWORD light_mode = 1;
    DWORD size = sizeof(light_mode);
    if (RegGetValueW(HKEY_CURRENT_USER, kGetPreferredBrightnessRegKey,
                     kGetPreferredBrightnessRegValue, RRF_RT_REG_DWORD,
                     nullptr, &light_mode, &size) == ERROR_SUCCESS) {
      enable_dark_mode = light_mode == 0;
    }
  }
  return SUCCEEDED(DwmSetWindowAttribute(window, DWMWA_USE_IMMERSIVE_DARK_MODE,
                                         &enable_dark_mode,
                                         sizeof(enable_dark_mode)));
}

RECT Win32Window::NormalBoundsInScreen(const WINDOWPLACEMENT& placement,
                                       const MONITORINFO& monitor) {
  RECT bounds = placement.rcNormalPosition;
  OffsetRect(&bounds, monitor.rcWork.left - monitor.rcMonitor.left,
             monitor.rcWork.top - monitor.rcMonitor.top);
  return bounds;
}

void Win32Window::SavePlacement() {
  WINDOWPLACEMENT placement = {sizeof(WINDOWPLACEMENT)};
  MONITORINFO monitor = {sizeof(MONITORINFO)};
  if (GetWindowPlacement(window_handle_, &placement) &&
      GetMonitorInfo(MonitorFromWindow(window_handle_, MONITOR_DEFAULTTONEAREST),
                     &monitor)) {
    const bool maximized = placement.showCmd == SW_SHOWMAXIMIZED ||
                           ((!shown_ || IsIconic(window_handle_)) && maximized_);
    WritePlacement(NormalBoundsInScreen(placement, monitor), maximized);
  }
}

void Win32Window::WritePlacement(const RECT& normal_bounds, bool maximized) {
  if (!IsValidNormalBounds(normal_bounds)) return;
  const StoredPlacement placement{normal_bounds, maximized ? 1L : 0L};
  if (RegSetKeyValueW(HKEY_CURRENT_USER, placement_key_.c_str(), kPlacementValue,
                      REG_BINARY, &placement, sizeof(placement)) != ERROR_SUCCESS) {
    OutputDebugStringW(L"Unable to save window placement.\n");
  }
}
