#ifndef RUNNER_TRAY_H_
#define RUNNER_TRAY_H_

#include <flutter/encodable_value.h>
#include <flutter/flutter_engine.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <optional>
#include <string>
#include <vector>

// Sent to the window by a second start of the app.
UINT ShowWindowMessage();

// The app's icon next to the clock, there as soon as Dart says what its menu
// reads. While it is there, closing the window only hides it.
class Tray {
 public:
  Tray(HWND window, flutter::FlutterEngine* engine);
  ~Tray();

  // Has to see messages before Flutter, which has an answer of its own to a
  // closed window. Empty for those that are not the tray's.
  std::optional<LRESULT> HandleMessage(UINT message, WPARAM wparam,
                                       LPARAM lparam);

 private:
  void AddIcon();
  // The tooltip, and |told| as a notification of its own.
  void Say(const std::wstring& told);
  void ShowMenu(int x, int y);
  void ShowWindow();

  HWND window_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::wstring open_, quit_, stop_;
  // A line for each device that sees this screen.
  std::vector<std::wstring> viewers_;
  bool shown_ = false;
};

#endif  // RUNNER_TRAY_H_
