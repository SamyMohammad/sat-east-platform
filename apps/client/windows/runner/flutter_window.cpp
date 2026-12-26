#include "flutter_window.h"

#include <optional>

#include "flutter/generated_plugin_registrant.h"

#include <flutter/encodable_value.h>

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  RegisterChannels();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

namespace {

// Defined in newer SDKs only (Windows 10 2004+); the value is stable.
constexpr DWORD kExcludeFromCapture = 0x00000011;  // WDA_EXCLUDEFROMCAPTURE
constexpr DWORD kMonitor = 0x00000001;             // WDA_MONITOR
constexpr DWORD kNone = 0x00000000;                // WDA_NONE

// Reads the affinity Windows reports for the window, or
// -1 when it cannot be read. 0 means the window is not protected.
int ReadAffinity(HWND hwnd) {
  DWORD affinity = 0;
  if (!::GetWindowDisplayAffinity(hwnd, &affinity)) {
    return -1;
  }
  return static_cast<int>(affinity);
}

}  // namespace

// Capture protection for the Dart side (SEC-13). "enable" is safe to repeat:
// the app re-applies it when the window regains focus.
void FlutterWindow::RegisterChannels() {
  auto messenger = flutter_controller_->engine()->messenger();

  secure_screen_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, "sat/secure_screen",
          &flutter::StandardMethodCodec::GetInstance());
  secure_screen_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const HWND hwnd = GetHandle();
        if (call.method_name() == "enable") {
          // Best mode first: the window is dropped from every capture.
          // WDA_MONITOR (black rectangle) is the fallback.
          if (!::SetWindowDisplayAffinity(hwnd, kExcludeFromCapture)) {
            ::SetWindowDisplayAffinity(hwnd, kMonitor);
          }
        } else if (call.method_name() == "disable") {
          ::SetWindowDisplayAffinity(hwnd, kNone);
        } else {
          result->NotImplemented();
          return;
        }
        const int affinity = ReadAffinity(hwnd);
        if (affinity < 0) {
          result->Error("affinity_unreadable",
                        "GetWindowDisplayAffinity failed");
          return;
        }
        result->Success(flutter::EncodableValue(affinity));
      });
}
