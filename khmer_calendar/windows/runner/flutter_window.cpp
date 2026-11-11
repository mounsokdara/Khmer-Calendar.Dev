#include "flutter_window.h"

#include <optional>

#include <flutter/standard_method_codec.h>

#include "autostart.h"
#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

void FlutterWindow::RegisterAutostartChannel() {
  autostart_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "khmer.autostart",
          &flutter::StandardMethodCodec::GetInstance());
  autostart_channel_->SetMethodCallHandler(
      [](const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
             result) {
        const std::string& method = call.method_name();
        if (method == "enable") {
          result->Success(flutter::EncodableValue(KhmerAutostartEnable()));
        } else if (method == "disable") {
          result->Success(flutter::EncodableValue(KhmerAutostartDisable()));
        } else if (method == "isEnabled") {
          result->Success(flutter::EncodableValue(KhmerAutostartIsEnabled()));
        } else if (method == "ensureRunning") {
          result->Success(
              flutter::EncodableValue(KhmerAutostartEnsureRunning()));
        } else {
          result->NotImplemented();
        }
      });
}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  RegisterAutostartChannel();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  if (background_) {
    // Hidden tool-style window: no taskbar entry, never shown, not activatable.
    HWND hwnd = GetHandle();
    if (hwnd != nullptr) {
      LONG_PTR ex = GetWindowLongPtr(hwnd, GWL_EXSTYLE);
      SetWindowLongPtr(hwnd, GWL_EXSTYLE,
                       ex | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE |
                           WS_EX_NOINHERITLAYOUT);
      // Move completely off-screen and hide.
      SetWindowPos(hwnd, nullptr, -32000, -32000, 1, 1,
                   SWP_NOZORDER | SWP_NOACTIVATE | SWP_HIDEWINDOW);
      ShowWindow(hwnd, SW_HIDE);
    }
  } else {
    flutter_controller_->engine()->SetNextFrameCallback([&]() {
      this->Show();
    });
    flutter_controller_->ForceRedraw();
  }

  return true;
}

void FlutterWindow::OnDestroy() {
  autostart_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Background service must stay alive at all costs.
  // Swallow every message that would normally close or destroy the window.
  if (background_) {
    switch (message) {
      case WM_CLOSE:
      case WM_QUIT:
      case WM_QUERYENDSESSION:
      case WM_ENDSESSION:
      case WM_DESTROY:
        // Never let the OS or shell kill the background process via the window.
        return 0;
      case WM_SYSCOMMAND:
        // Block SC_CLOSE from the system menu / task manager "End task" on the
        // window itself (Task Manager process kill still works, of course).
        if ((wparam & 0xFFF0) == SC_CLOSE) {
          return 0;
        }
        break;
      default:
        break;
    }
  }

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
