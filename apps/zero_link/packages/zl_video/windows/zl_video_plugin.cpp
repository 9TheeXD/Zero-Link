#include "include/zl_video/zl_video_plugin.h"

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <flutter/standard_method_codec.h>

#include <dxgi.h>
#include <windows.h>

#include <functional>
#include <map>
#include <memory>
#include <optional>
#include <string>
#include <variant>
#include <vector>

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;

struct Picture {
  void* handle;
  uint32_t width;
  uint32_t height;
};

// crates/core-media/src/texture.rs, in the library that Dart has loaded by then.
struct Rust {
  void (*add)(int64_t texture, int64_t adapter, void (*redraw)(void*), void* user);
  void (*remove)(int64_t texture);
  bool (*picture)(int64_t texture, Picture* picture);
};

const Rust* LoadRust() {
  static const Rust loaded = [] {
    Rust rust = {};
    HMODULE library = LoadLibraryW(L"rust_lib_zero_link.dll");
    if (library == nullptr) return rust;
    rust.add = reinterpret_cast<decltype(rust.add)>(GetProcAddress(library, "zl_video_add"));
    rust.remove =
        reinterpret_cast<decltype(rust.remove)>(GetProcAddress(library, "zl_video_remove"));
    rust.picture =
        reinterpret_cast<decltype(rust.picture)>(GetProcAddress(library, "zl_video_picture"));
    return rust;
  }();
  return loaded.add && loaded.remove && loaded.picture ? &loaded : nullptr;
}

struct Texture {
  explicit Texture(flutter::TextureRegistrar* registrar)
      : registrar(registrar),
        variant(flutter::GpuSurfaceTexture(kFlutterDesktopGpuSurfaceTypeDxgiSharedHandle,
                                           [this](size_t, size_t) { return Newest(); })) {}

  // On Flutter's raster thread. The surface stays as it is until the next call.
  const FlutterDesktopGpuSurfaceDescriptor* Newest() {
    Picture picture;
    if (!LoadRust()->picture(id, &picture)) return nullptr;
    surface.struct_size = sizeof(surface);
    surface.handle = picture.handle;
    surface.width = surface.visible_width = picture.width;
    surface.height = surface.visible_height = picture.height;
    surface.format = kFlutterDesktopPixelFormatBGRA8888;
    return &surface;
  }

  // From the decoder's thread.
  static void Redraw(void* user) {
    auto* texture = static_cast<Texture*>(user);
    texture->registrar->MarkTextureFrameAvailable(texture->id);
  }

  flutter::TextureRegistrar* registrar;
  int64_t id = -1;
  FlutterDesktopGpuSurfaceDescriptor surface = {};
  flutter::TextureVariant variant;
};

// Keeps the keys that Windows would act on itself for the other device. All others arrive the usual
// way.
class KeyGrab {
 public:
  using Send = std::function<void(int usage, bool down)>;

  ~KeyGrab() { Stop(); }

  bool Start(HWND window, Send send) {
    Stop();
    window_ = window;
    send_ = std::move(send);
    current_ = this;
    hook_ = SetWindowsHookExW(WH_KEYBOARD_LL, Hook, GetModuleHandleW(nullptr), 0);
    return hook_ != nullptr;
  }

  void Stop() {
    if (hook_ != nullptr) UnhookWindowsHookEx(hook_);
    hook_ = nullptr;
    current_ = nullptr;
    held_.clear();
  }

 private:
  // USB HID usage, or 0 for a key that is left alone.
  static int Usage(const KBDLLHOOKSTRUCT& key) {
    const bool alt = (key.flags & LLKHF_ALTDOWN) != 0;
    const bool control = (GetAsyncKeyState(VK_CONTROL) & 0x8000) != 0;
    switch (key.vkCode) {
      case VK_LWIN:
        return 0xe3;
      case VK_RWIN:
        return 0xe7;
      case VK_SNAPSHOT:
        return 0x46;
      case VK_TAB:
        return alt ? 0x2b : 0;
      case VK_ESCAPE:
        return alt || control ? 0x29 : 0;
      default:
        return 0;
    }
  }

  // On the thread that started it.
  static LRESULT CALLBACK Hook(int code, WPARAM message, LPARAM data) {
    KeyGrab* self = current_;
    if (code == HC_ACTION && self != nullptr && GetForegroundWindow() == self->window_) {
      const auto& key = *reinterpret_cast<const KBDLLHOOKSTRUCT*>(data);
      const bool down = message == WM_KEYDOWN || message == WM_SYSKEYDOWN;
      const int usage = Usage(key);
      if (down && usage != 0) {
        self->held_[key.vkCode] = usage;
        self->send_(usage, true);
        return 1;
      }
      // Whatever was held back when it went down, even if Alt went up first.
      const auto held = self->held_.find(key.vkCode);
      if (!down && held != self->held_.end()) {
        self->send_(held->second, false);
        self->held_.erase(held);
        return 1;
      }
    }
    return CallNextHookEx(nullptr, code, message, data);
  }

  static inline KeyGrab* current_ = nullptr;
  HHOOK hook_ = nullptr;
  HWND window_ = nullptr;
  Send send_;
  std::map<DWORD, int> held_;
};

class ZlVideoPlugin : public flutter::Plugin {
 public:
  using Channel = flutter::MethodChannel<EncodableValue>;

  explicit ZlVideoPlugin(flutter::PluginRegistrarWindows* registrar)
      : registrar_(registrar),
        textures_(registrar->texture_registrar()),
        channel_(std::make_unique<Channel>(registrar->messenger(), "zl_video",
                                           &flutter::StandardMethodCodec::GetInstance())) {
    channel_->SetMethodCallHandler(
        [this](const auto& call, auto result) { OnCall(call, std::move(result)); });
  }

  ~ZlVideoPlugin() override {
    while (!created_.empty()) Dispose(created_.begin()->first);
    CaptureMouse(false);
  }

 private:
  void OnCall(const flutter::MethodCall<EncodableValue>& call,
              std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
    const std::string& method = call.method_name();
    const EncodableValue* argument = call.arguments();
    const bool on = argument != nullptr && std::holds_alternative<bool>(*argument) &&
                    std::get<bool>(*argument);
    if (method == "create") {
      if (LoadRust() == nullptr) return result->Error("library", "The video library is missing");
      return result->Success(EncodableValue(Create()));
    } else if (method == "dispose") {
      Dispose(argument->LongValue());
    } else if (method == "grabKeys") {
      return result->Success(EncodableValue(GrabKeys(on)));
    } else if (method == "captureMouse") {
      return result->Success(EncodableValue(CaptureMouse(on)));
    } else if (method == "fullScreen") {
      FullScreen(on);
    } else if (method != "show" && method != "hide") {
      return result->NotImplemented();
    }
    result->Success();
  }

  int64_t Create() {
    auto texture = std::make_unique<Texture>(textures_);
    texture->id = textures_->RegisterTexture(&texture->variant);
    const int64_t id = texture->id;
    LoadRust()->add(id, Adapter(), Texture::Redraw, texture.get());
    created_[id] = std::move(texture);
    return id;
  }

  void Dispose(int64_t id) {
    const auto found = created_.find(id);
    if (found == created_.end()) return;
    LoadRust()->remove(id);
    // Flutter may still be drawing it.
    Texture* texture = found->second.release();
    created_.erase(found);
    textures_->UnregisterTexture(id, [texture] { delete texture; });
  }

  // The LUID of the GPU that Flutter draws with, where a shared texture has to be made.
  int64_t Adapter() {
    IDXGIAdapter* adapter = nullptr;
    if (!registrar_->GetGraphicsAdapter(&adapter) || adapter == nullptr) return 0;
    DXGI_ADAPTER_DESC description = {};
    const HRESULT described = adapter->GetDesc(&description);
    adapter->Release();
    if (FAILED(described)) return 0;
    return static_cast<int64_t>(description.AdapterLuid.HighPart) << 32 |
           description.AdapterLuid.LowPart;
  }

  HWND Window() {
    flutter::FlutterView* view = registrar_->GetView();
    return view == nullptr ? nullptr : GetAncestor(view->GetNativeWindow(), GA_ROOT);
  }

  bool GrabKeys(bool on) {
    if (!on) {
      grab_.Stop();
      return true;
    }
    return grab_.Start(Window(), [this](int usage, bool down) {
      channel_->InvokeMethod("key", std::make_unique<EncodableValue>(EncodableMap{
                                        {EncodableValue("usage"), EncodableValue(usage)},
                                        {EncodableValue("down"), EncodableValue(down)},
                                    }));
    });
  }

  // The pointer stays where it is, and the mouse itself says how far it went. Windows lets go of the
  // pointer when another window comes to the front, and Dart then turns this off.
  bool CaptureMouse(bool on) {
    if (moves_) {
      registrar_->UnregisterTopLevelWindowProcDelegate(*moves_);
      moves_.reset();
      ClipCursor(nullptr);
    }
    // 1 and 2 are the page for generic devices and the mouse on it.
    RAWINPUTDEVICE mouse = {1, 2, 0, Window()};
    POINT at;
    if (!on) {
      mouse.dwFlags = RIDEV_REMOVE;
      mouse.hwndTarget = nullptr;
      RegisterRawInputDevices(&mouse, 1, sizeof(mouse));
      return true;
    }
    if (mouse.hwndTarget == nullptr || !GetCursorPos(&at) ||
        !RegisterRawInputDevices(&mouse, 1, sizeof(mouse))) {
      return false;
    }
    const RECT spot = {at.x, at.y, at.x + 1, at.y + 1};
    ClipCursor(&spot);
    moves_ = registrar_->RegisterTopLevelWindowProcDelegate(
        [this](HWND, UINT message, WPARAM, LPARAM data) -> std::optional<LRESULT> {
          if (message == WM_INPUT) Moved(reinterpret_cast<HRAWINPUT>(data));
          return std::nullopt;
        });
    return true;
  }

  void Moved(HRAWINPUT input) {
    RAWINPUT raw;
    UINT size = sizeof(raw);
    if (GetRawInputData(input, RID_INPUT, &raw, &size, sizeof(RAWINPUTHEADER)) == UINT(-1)) return;
    const RAWMOUSE& mouse = raw.data.mouse;
    if (raw.header.dwType != RIM_TYPEMOUSE || (mouse.usFlags & MOUSE_MOVE_ABSOLUTE) != 0 ||
        (mouse.lLastX == 0 && mouse.lLastY == 0)) {
      return;
    }
    channel_->InvokeMethod("moved", std::make_unique<EncodableValue>(std::vector<double>{
                                        double(mouse.lLastX), double(mouse.lLastY)}));
  }

  void FullScreen(bool on) {
    HWND window = Window();
    if (window == nullptr || on == full_screen_) return;
    const LONG_PTR style = GetWindowLongPtrW(window, GWL_STYLE);
    constexpr UINT kKeep = SWP_NOOWNERZORDER | SWP_FRAMECHANGED | SWP_NOZORDER;
    if (on) {
      MONITORINFO monitor = {sizeof(monitor)};
      before_.length = sizeof(before_);
      if (!GetWindowPlacement(window, &before_) ||
          !GetMonitorInfoW(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST), &monitor)) {
        return;
      }
      const RECT& area = monitor.rcMonitor;
      SetWindowLongPtrW(window, GWL_STYLE, style & ~WS_OVERLAPPEDWINDOW);
      SetWindowPos(window, nullptr, area.left, area.top, area.right - area.left,
                   area.bottom - area.top, kKeep);
    } else {
      SetWindowLongPtrW(window, GWL_STYLE, style | WS_OVERLAPPEDWINDOW);
      SetWindowPlacement(window, &before_);
      SetWindowPos(window, nullptr, 0, 0, 0, 0, kKeep | SWP_NOMOVE | SWP_NOSIZE);
    }
    full_screen_ = on;
  }

  flutter::PluginRegistrarWindows* registrar_;
  flutter::TextureRegistrar* textures_;
  std::unique_ptr<Channel> channel_;
  std::map<int64_t, std::unique_ptr<Texture>> created_;
  KeyGrab grab_;
  // Set while the mouse is captured.
  std::optional<int> moves_;
  bool full_screen_ = false;
  WINDOWPLACEMENT before_ = {};
};

}  // namespace

void ZlVideoPluginRegisterWithRegistrar(FlutterDesktopPluginRegistrarRef registrar) {
  auto* windows =
      flutter::PluginRegistrarManager::GetInstance()->GetRegistrar<flutter::PluginRegistrarWindows>(
          registrar);
  windows->AddPlugin(std::make_unique<ZlVideoPlugin>(windows));
}
