#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <appmodel.h>

#include <optional>
#include <string>

#include "flutter_window.h"
#include "utils.h"

namespace {

// Window title, also the lookup key for the single-instance check below.
constexpr wchar_t kWindowTitle[] = L"Elmenshawy Math";
// Same class name the runner registers in win32_window.cpp.
constexpr wchar_t kWindowClassName[] = L"FLUTTER_RUNNER_WIN32_WINDOW";
// "Local\\" scopes the mutex to the signed-in user's session, so two users on
// one PC can each run the app, but one user cannot run it twice. A packaged
// build appends its package family name, so the Store, staging and unpackaged
// apps run side by side.
constexpr wchar_t kInstanceMutexName[] = L"Local\\ElmenshawyMath.SingleInstance";

// The package family name of |process|: empty when it runs unpackaged, no value
// when it cannot be read.
std::optional<std::wstring> PackageFamilyName(HANDLE process) {
  wchar_t name[PACKAGE_FAMILY_NAME_MAX_LENGTH + 1] = {};
  UINT32 length = ARRAYSIZE(name);
  const LONG result = ::GetPackageFamilyName(process, &length, name);
  if (result == ERROR_SUCCESS) {
    return std::wstring(name);
  }
  if (result == APPMODEL_ERROR_NO_PACKAGE) {
    return std::wstring();
  }
  return std::nullopt;
}

// Whether |window| belongs to a process of the package |family|.
bool BelongsToPackage(HWND window, const std::wstring& family) {
  DWORD process_id = 0;
  ::GetWindowThreadProcessId(window, &process_id);
  HANDLE process =
      ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, process_id);
  if (process == nullptr) {
    return false;
  }
  const std::optional<std::wstring> other = PackageFamilyName(process);
  ::CloseHandle(process);
  return other == family;
}

// Brings the window of the running instance of the same package to the front.
// The first instance may still be creating its window, so retry for a short
// while. Other builds share the class and title, so check each match.
void FocusRunningInstance(const std::wstring& family) {
  for (int attempt = 0; attempt < 20; ++attempt) {
    HWND existing = nullptr;
    while ((existing = ::FindWindowExW(nullptr, existing, kWindowClassName,
                                       kWindowTitle)) != nullptr) {
      if (BelongsToPackage(existing, family)) {
        if (::IsIconic(existing)) {
          ::ShowWindow(existing, SW_RESTORE);
        }
        ::SetForegroundWindow(existing);
        return;
      }
    }
    ::Sleep(150);
  }
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // One instance per user: a second launch focuses the first and exits.
  const std::wstring family =
      PackageFamilyName(::GetCurrentProcess()).value_or(std::wstring());
  std::wstring mutex_name = kInstanceMutexName;
  if (!family.empty()) {
    mutex_name += L"." + family;
  }
  HANDLE instance_mutex = ::CreateMutexW(nullptr, TRUE, mutex_name.c_str());
  if (instance_mutex != nullptr && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    FocusRunningInstance(family);
    ::CloseHandle(instance_mutex);
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(kWindowTitle, origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (instance_mutex != nullptr) {
    ::CloseHandle(instance_mutex);
  }
  return EXIT_SUCCESS;
}
