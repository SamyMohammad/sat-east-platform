#ifndef RUNNER_WIN32_WINDOW_H_
#define RUNNER_WIN32_WINDOW_H_

#include <windows.h>

#include <optional>
#include <string>

// A class abstraction for a high DPI-aware Win32 Window. Intended to be
// inherited from by classes that wish to specialize with custom
// rendering and input handling
class Win32Window {
 public:
  struct Size {
    int width;
    int height;
    Size(int width, int height) : width(width), height(height) {}
  };

  Win32Window();
  virtual ~Win32Window();

  // Creates a hidden window using its saved placement or a centered default
  // of |size| logical pixels, fitted to the primary monitor's work area.
  bool Create(const std::wstring& title, const Size& size);

  // Shows the window once, using its initial maximized state.
  void Show();

  // Release OS resources associated with window.
  void Destroy();

  // Inserts |content| into the window tree.
  void SetChildContent(HWND content);

  // Returns the backing Window handle to enable clients to set icon and other
  // window properties. Returns nullptr if the window has been destroyed.
  HWND GetHandle();

  // If true, closing this window will quit the application.
  void SetQuitOnClose(bool quit_on_close);

  // Return a RECT representing the bounds of the current client area.
  RECT GetClientArea();

 protected:
  // Processes and route salient window messages for mouse handling,
  // size change and DPI. Delegates handling of these to member overloads that
  // inheriting classes can handle.
  virtual LRESULT MessageHandler(HWND window,
                                 UINT const message,
                                 WPARAM const wparam,
                                 LPARAM const lparam) noexcept;

  // Called when Create is called, allowing subclass window-related
  // setup. Subclasses should return false if setup fails.
  virtual bool OnCreate();

  // Called during WM_DESTROY, while the window handle is still valid.
  virtual void OnDestroy();

  bool SetTitleBarDark(std::optional<bool> dark);

  virtual void SavePlacement();
  void WritePlacement(const RECT& normal_bounds, bool maximized);
  static RECT NormalBoundsInScreen(const WINDOWPLACEMENT& placement,
                                   const MONITORINFO& monitor);

 private:
  friend class WindowClassRegistrar;

  // OS callback called by message pump. Handles the WM_NCCREATE message which
  // is passed when the non-client area is being created and enables automatic
  // non-client DPI scaling so that the non-client area automatically
  // responds to changes in DPI. All other messages are handled by
  // MessageHandler.
  static LRESULT CALLBACK WndProc(HWND const window,
                                  UINT const message,
                                  WPARAM const wparam,
                                  LPARAM const lparam) noexcept;

  // Retrieves a class instance pointer for |window|
  static Win32Window* GetThisFromHandle(HWND const window) noexcept;

  bool UpdateTheme(HWND window);

  bool quit_on_close_ = false;
  bool placement_ready_ = false;
  bool shown_ = false;
  bool maximized_ = false;
  std::wstring placement_key_;
  std::optional<bool> title_bar_dark_;

  // window handle for top level window.
  HWND window_handle_ = nullptr;

  // window handle for hosted content.
  HWND child_content_ = nullptr;
};

#endif  // RUNNER_WIN32_WINDOW_H_
