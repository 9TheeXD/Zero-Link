#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "tray.h"
#include "utils.h"

namespace {

constexpr wchar_t kTitle[] = L"Zero Link";

// Whether the app already runs. If so its window, which may only be in the
// tray, comes to the front.
bool ShowRunning() {
  // One that is still starting, or ending for an update, gets a moment.
  for (int tries = 0; tries < 50; ++tries) {
    // Held until the process ends.
    HANDLE only = ::CreateMutexW(nullptr, FALSE, L"Local\\net.yumistack.zerolink");
    if (::GetLastError() != ERROR_ALREADY_EXISTS) return false;
    if (HWND window = ::FindWindowW(kWindowClassName, kTitle)) {
      DWORD process = 0;
      ::GetWindowThreadProcessId(window, &process);
      ::AllowSetForegroundWindow(process);
      ::PostMessageW(window, ShowWindowMessage(), 0, 0);
      return true;
    }
    if (only) ::CloseHandle(only);
    ::Sleep(100);
  }
  return false;
}

// With administrator rights: `--extra-display install` puts the driver of the
// extra displays on this PC, with one to turn on beside those that are.
// `--extra-display fit` leaves it only those that are on, and
// `--extra-display remove` takes it away.
int ExtraDisplay(const std::string& what) {
  HMODULE library = ::LoadLibraryW(L"rust_lib_zero_link.dll");
  if (!library) return EXIT_FAILURE;
  auto run = reinterpret_cast<int (*)(int)>(
      ::GetProcAddress(library, "zl_extra_display"));
  return run ? run(what == "install" ? 1 : what == "fit" ? 0 : -1)
             : EXIT_FAILURE;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();
  if (command_line_arguments.size() >= 2 &&
      command_line_arguments[0] == "--extra-display") {
    return ExtraDisplay(command_line_arguments[1]);
  }

  if (ShowRunning()) {
    return EXIT_SUCCESS;
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");
  // Flutter's new renderer sometimes left the whole window green when a view opened, until the app was
  // started again. It has known trouble with shared textures, which every view here is.
  project.set_impeller_switch(flutter::ImpellerSwitch::Disabled);

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1040, 720);
  if (!window.Create(kTitle, origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  // At once, without waiting for threads that may still be busy: a process left
  // behind would hold the files an update replaces, and keep the app from opening.
  window.RemoveTray();
  ::ShowWindow(window.GetHandle(), SW_HIDE);
  // The router would keep its port open for some minutes. Takes 1.5 seconds at most.
  if (const HMODULE rust = ::GetModuleHandleW(L"rust_lib_zero_link.dll")) {
    using Quit = void (*)();
    if (const auto quit =
            reinterpret_cast<Quit>(::GetProcAddress(rust, "zero_link_quit"))) {
      quit();
    }
  }
  ::TerminateProcess(::GetCurrentProcess(), EXIT_SUCCESS);
  return EXIT_SUCCESS;
}
