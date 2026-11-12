#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <exception>
#include <string>

#include "flutter_window.h"
#include "startup_log.h"
#include "utils.h"

namespace {

void ShowFatalError(const wchar_t* message) {
  MessageBoxW(nullptr, message, L"Movva by Anandam",
              MB_ICONERROR | MB_OK | MB_TOPMOST);
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  LogStartup("wWinMain: start");

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  HRESULT com_result =
      ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
  LogStartup(("wWinMain: CoInitializeEx hr=" +
              std::to_string(static_cast<long>(com_result)))
                 .c_str());

  try {
    flutter::DartProject project(L"data");

    // PENTING: Flutter 3.47+ memakai Impeller sebagai renderer default di
    // Windows. Pada PC lama (GPU Intel generasi awal / driver OpenGL usang)
    // Impeller gagal membuat surface sehingga aplikasi tampil blank/putih
    // saat start. Pakai Skia (opt-out Impeller) agar tetap kompatibel.
    //
    // API ini belum ada di SDK Flutter lama, jadi hanya dipakai jika tersedia
    // (dideteksi oleh windows/runner/CMakeLists.txt). Build release tetap
    // dipin ke Flutter 3.44.9 (versi terakhir sebelum Impeller jadi default).
#ifdef FLUTTER_HAS_IMPELLER_SWITCH
    project.set_impeller_switch(flutter::ImpellerSwitch::Disabled);
    LogStartup("wWinMain: Impeller disabled");
#else
    LogStartup("wWinMain: Impeller switch not available (SDK lama)");
#endif

    std::vector<std::string> command_line_arguments =
        GetCommandLineArguments();

    project.set_dart_entrypoint_arguments(std::move(command_line_arguments));
    LogStartup("wWinMain: DartProject ready");

    FlutterWindow window(project);
    Win32Window::Point origin(10, 10);
    Win32Window::Size size(1280, 720);
    if (!window.Create(L"stok_anandam", origin, size)) {
      LogStartup("wWinMain: window.Create FAILED");
      ShowFatalError(
          L"Gagal membuat jendela aplikasi.\n\n"
          L"Log: %LOCALAPPDATA%\\Movva\\startup_native.log");
      ::CoUninitialize();
      return EXIT_FAILURE;
    }
    LogStartup("wWinMain: window created; entering message loop");

    window.SetQuitOnClose(true);

    ::MSG msg;
    while (::GetMessage(&msg, nullptr, 0, 0)) {
      ::TranslateMessage(&msg);
      ::DispatchMessage(&msg);
    }
    LogStartup("wWinMain: message loop ended");
  } catch (const std::exception& error) {
    LogStartup((std::string("wWinMain: EXCEPTION ") + error.what()).c_str());
    ShowFatalError(
        L"Aplikasi gagal memulai (exception).\n\n"
        L"Log: %LOCALAPPDATA%\\Movva\\startup_native.log");
    ::CoUninitialize();
    return EXIT_FAILURE;
  } catch (...) {
    LogStartup("wWinMain: UNKNOWN EXCEPTION");
    ShowFatalError(
        L"Aplikasi gagal memulai (unknown error).\n\n"
        L"Log: %LOCALAPPDATA%\\Movva\\startup_native.log");
    ::CoUninitialize();
    return EXIT_FAILURE;
  }

  ::CoUninitialize();
  LogStartup("wWinMain: exit success");
  return EXIT_SUCCESS;
}
