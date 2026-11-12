#include "flutter_window.h"

#include <exception>
#include <memory>
#include <optional>
#include <string>

#include "flutter/generated_plugin_registrant.h"
#include "startup_log.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  LogStartup("FlutterWindow::OnCreate start");

  if (!Win32Window::OnCreate()) {
    LogStartup("FlutterWindow::OnCreate: Win32Window::OnCreate FAILED");
    return false;
  }

  RECT frame = GetClientArea();
  LogStartup(("FlutterWindow::OnCreate: client area " +
              std::to_string(frame.right - frame.left) + "x" +
              std::to_string(frame.bottom - frame.top))
                 .c_str());

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  LogStartup("FlutterWindow::OnCreate: FlutterViewController created");

  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    LogStartup(
        "FlutterWindow::OnCreate: engine or view is NULL -> FAILED "
        "(GPU/renderer tidak bisa membuat surface)");
    return false;
  }
  LogStartup("FlutterWindow::OnCreate: engine & view OK");

  LogStartup("FlutterWindow::OnCreate: RegisterPlugins start");
  try {
    RegisterPlugins(flutter_controller_->engine());
    LogStartup("FlutterWindow::OnCreate: RegisterPlugins OK");
  } catch (const std::exception& error) {
    LogStartup((std::string("FlutterWindow::OnCreate: RegisterPlugins "
                            "EXCEPTION: ") +
                error.what())
                   .c_str());
    throw;
  } catch (...) {
    LogStartup(
        "FlutterWindow::OnCreate: RegisterPlugins UNKNOWN EXCEPTION");
    throw;
  }

  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  LogStartup("FlutterWindow::OnCreate: SetChildContent done");

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    LogStartup("FlutterWindow: FIRST FRAME rendered -> Show window");
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();
  LogStartup("FlutterWindow::OnCreate: ForceRedraw called");

  return true;
}

void FlutterWindow::OnDestroy() {
  LogStartup("FlutterWindow::OnDestroy");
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
