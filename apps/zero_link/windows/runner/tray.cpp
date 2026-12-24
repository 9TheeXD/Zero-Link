#include "tray.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <algorithm>
#include <cstdlib>
#include <variant>

#include "resource.h"

namespace {

constexpr UINT kIconMessage = WM_APP + 1;
constexpr UINT_PTR kOpen = 1, kQuit = 2, kStop = 3;

std::wstring Utf16(const std::string& text) {
  const int from = static_cast<int>(text.size());
  std::wstring wide(::MultiByteToWideChar(CP_UTF8, 0, text.data(), from,
                                          nullptr, 0),
                    L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, text.data(), from, wide.data(),
                        static_cast<int>(wide.size()));
  return wide;
}

NOTIFYICONDATAW IconData(HWND window) {
  NOTIFYICONDATAW data = {};
  data.cbSize = sizeof(data);
  data.hWnd = window;
  data.uID = 1;
  return data;
}

// Explorer sends it when it wants the icons again.
UINT TaskbarCreatedMessage() {
  static const UINT message = ::RegisterWindowMessageW(L"TaskbarCreated");
  return message;
}

}  // namespace

UINT ShowWindowMessage() {
  static const UINT message = ::RegisterWindowMessageW(L"ZeroLinkShowWindow");
  return message;
}

Tray::Tray(HWND window, flutter::FlutterEngine* engine)
    : window_(window),
      channel_(std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          engine->messenger(), "zero_link/tray",
          &flutter::StandardMethodCodec::GetInstance())) {
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "open") {
      ShowWindow();
      return result->Success();
    }
    const auto& labels =
        std::get<flutter::EncodableList>(*call.arguments());
    std::vector<std::wstring> texts;
    for (const auto& label : labels) {
      texts.push_back(Utf16(std::get<std::string>(label)));
    }
    open_ = texts[0];
    quit_ = texts[1];
    stop_ = texts.size() > 2 ? texts[2] : L"";
    const std::vector<std::wstring> viewers(
        texts.begin() + std::min<size_t>(texts.size(), 3), texts.end());
    std::wstring told;
    if (viewers.size() > viewers_.size()) told = viewers.back();
    viewers_ = viewers;
    if (!shown_) AddIcon();
    Say(told);
    result->Success();
  });
}

Tray::~Tray() {
  NOTIFYICONDATAW data = IconData(window_);
  ::Shell_NotifyIconW(NIM_DELETE, &data);
}

void Tray::AddIcon() {
  NOTIFYICONDATAW data = IconData(window_);
  data.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP | NIF_SHOWTIP;
  data.uCallbackMessage = kIconMessage;
  // Shared, so there is nothing to free.
  data.hIcon = static_cast<HICON>(::LoadImageW(
      ::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      ::GetSystemMetrics(SM_CXSMICON), ::GetSystemMetrics(SM_CYSMICON),
      LR_SHARED));
  ::lstrcpynW(data.szTip, L"Zero Link", ARRAYSIZE(data.szTip));
  // Explorer also asks for icons it still has, when the scale of the display
  // changes, and would not add them twice.
  ::Shell_NotifyIconW(NIM_DELETE, &data);
  shown_ = ::Shell_NotifyIconW(NIM_ADD, &data) != FALSE;
  data.uVersion = NOTIFYICON_VERSION_4;
  ::Shell_NotifyIconW(NIM_SETVERSION, &data);
  channel_->InvokeMethod("shown",
                         std::make_unique<flutter::EncodableValue>(shown_));
}

void Tray::Say(const std::wstring& told) {
  std::wstring tip = viewers_.empty() ? L"Zero Link" : L"";
  for (const auto& viewer : viewers_) {
    tip += (tip.empty() ? L"" : L"\n") + viewer;
  }
  NOTIFYICONDATAW data = IconData(window_);
  data.uFlags = NIF_TIP | NIF_SHOWTIP;
  ::lstrcpynW(data.szTip, tip.c_str(), ARRAYSIZE(data.szTip));
  if (!told.empty()) {
    data.uFlags |= NIF_INFO;
    data.dwInfoFlags = NIIF_INFO | NIIF_NOSOUND;
    ::lstrcpynW(data.szInfoTitle, L"Zero Link", ARRAYSIZE(data.szInfoTitle));
    ::lstrcpynW(data.szInfo, told.c_str(), ARRAYSIZE(data.szInfo));
  }
  ::Shell_NotifyIconW(NIM_MODIFY, &data);
}

void Tray::ShowMenu(int x, int y) {
  HMENU menu = ::CreatePopupMenu();
  if (!viewers_.empty()) {
    for (const auto& viewer : viewers_) {
      std::wstring text;
      // One & would underline the letter after it.
      for (const wchar_t c : viewer) text += c == L'&' ? L"&&" : std::wstring(1, c);
      ::AppendMenuW(menu, MF_STRING | MF_GRAYED, 0, text.c_str());
    }
    ::AppendMenuW(menu, MF_STRING, kStop, stop_.c_str());
    ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  }
  ::AppendMenuW(menu, MF_STRING, kOpen, open_.c_str());
  ::AppendMenuW(menu, MF_STRING, kQuit, quit_.c_str());
  ::SetMenuDefaultItem(menu, kOpen, FALSE);
  // Without this a click elsewhere does not close the menu.
  ::SetForegroundWindow(window_);
  const auto chosen = static_cast<UINT_PTR>(::TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON, x, y, 0, window_,
      nullptr));
  ::DestroyMenu(menu);
  if (chosen == kStop) channel_->InvokeMethod("stopSharing", nullptr);
  if (chosen == kOpen) ShowWindow();
  if (chosen == kQuit) ::PostQuitMessage(EXIT_SUCCESS);
}

void Tray::ShowWindow() {
  ::ShowWindow(window_, ::IsIconic(window_) ? SW_RESTORE : SW_SHOW);
  ::SetForegroundWindow(window_);
}

std::optional<LRESULT> Tray::HandleMessage(UINT message, WPARAM wparam,
                                           LPARAM lparam) {
  if (message == WM_CLOSE && shown_) {
    ::ShowWindow(window_, SW_HIDE);
    return 0;
  }
  if (message == kIconMessage) {
    switch (LOWORD(lparam)) {
      case NIN_SELECT:
      case NIN_KEYSELECT:
        ShowWindow();
        break;
      case WM_CONTEXTMENU:
        ShowMenu(static_cast<short>(LOWORD(wparam)),
                 static_cast<short>(HIWORD(wparam)));
        break;
    }
    return 0;
  }
  if (message == ShowWindowMessage()) {
    ShowWindow();
    return 0;
  }
  if (message == TaskbarCreatedMessage() && !open_.empty()) {
    AddIcon();
    Say(L"");
    // Not lost if the icon could not come back.
    if (!shown_) ShowWindow();
  }
  return std::nullopt;
}
