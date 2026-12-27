#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <memory>

#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  void SavePlacement() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Capture protection (sat/secure_screen).
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      secure_screen_channel_;

  // Window helpers for the Dart side (sat/window).
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      window_channel_;

  // Placement and style to return to when full screen ends.
  WINDOWPLACEMENT saved_placement_ = {sizeof(WINDOWPLACEMENT)};
  RECT saved_normal_bounds_ = {};
  LONG_PTR saved_style_ = 0;
  // True while we are the reason the window is borderless; exit restores
  // whenever it is set, even if the window was moved or resized meanwhile.
  bool borderless_by_us_ = false;

  void RegisterChannels();
  void ShowAfterStartup();

  // True when the window really is borderless over its whole monitor.
  bool IsFullScreen();

  // Tries to reach |enable| and returns the state the window is really in.
  bool SetFullScreen(bool enable);
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
