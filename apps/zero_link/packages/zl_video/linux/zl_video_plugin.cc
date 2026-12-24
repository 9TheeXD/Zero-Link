#include "include/zl_video/zl_video_plugin.h"

#include <dlfcn.h>
#include <gdk/gdkwayland.h>
#include <gtk/gtk.h>

#include <cstring>
#include <map>

#include "pointer-constraints.h"
#include "relative-pointer.h"

namespace {

struct Picture {
  const uint8_t* pixels;
  uint32_t width;
  uint32_t height;
};

// crates/core-media/src/texture.rs, in the library that Dart has loaded by then.
struct Rust {
  void (*add)(int64_t texture, int64_t adapter, void (*redraw)(void*), void* user);
  void (*remove)(int64_t texture);
  bool (*picture)(int64_t texture, Picture* picture);
};

const Rust* rust() {
  static const Rust loaded = [] {
    void* library = dlopen("librust_lib_zero_link.so", RTLD_NOW);
    if (library == nullptr) g_warning("%s", dlerror());
    const auto find = [library](const char* name) {
      return library == nullptr ? nullptr : dlsym(library, name);
    };
    Rust rust;
    rust.add = reinterpret_cast<decltype(rust.add)>(find("zl_video_add"));
    rust.remove = reinterpret_cast<decltype(rust.remove)>(find("zl_video_remove"));
    rust.picture = reinterpret_cast<decltype(rust.picture)>(find("zl_video_picture"));
    return rust;
  }();
  return loaded.add && loaded.remove && loaded.picture ? &loaded : nullptr;
}

}  // namespace

// shortcut: Flutter uploads the pixels again for each picture, a few ms at 4K. A GL texture made
// from a DMA-BUF would not, but on X11 Flutter may draw through GLX, which cannot import one, and
// neither can NVIDIA's decoder export one. Do it when 4K views on Wayland matter.
G_DECLARE_FINAL_TYPE(ZlVideoTexture, zl_video_texture, ZL_VIDEO, TEXTURE, FlPixelBufferTexture)

struct _ZlVideoTexture {
  FlPixelBufferTexture parent_instance;
  FlTextureRegistrar* registrar;
};

G_DEFINE_TYPE(ZlVideoTexture, zl_video_texture, fl_pixel_buffer_texture_get_type())

// On Flutter's raster thread. The pixels stay until the next call.
static gboolean copy_pixels(FlPixelBufferTexture* texture, const uint8_t** pixels, uint32_t* width,
                            uint32_t* height, GError** error) {
  Picture picture;
  if (!rust()->picture(fl_texture_get_id(FL_TEXTURE(texture)), &picture)) {
    // Drawn before the first picture came, which must not be an error on every frame.
    static const uint8_t transparent[4] = {};
    picture = {transparent, 1, 1};
  }
  *pixels = picture.pixels;
  *width = picture.width;
  *height = picture.height;
  return TRUE;
}

static void zl_video_texture_class_init(ZlVideoTextureClass* type) {
  FL_PIXEL_BUFFER_TEXTURE_CLASS(type)->copy_pixels = copy_pixels;
}

static void zl_video_texture_init(ZlVideoTexture* self) {}

// From the decoder's thread.
static void redraw(void* user) {
  ZlVideoTexture* texture = ZL_VIDEO_TEXTURE(user);
  fl_texture_registrar_mark_texture_frame_available(texture->registrar, FL_TEXTURE(texture));
}

struct Plugin {
  FlPluginRegistrar* registrar;
  FlTextureRegistrar* textures;
  FlMethodChannel* channel;
  // Each with a reference of its own.
  std::map<int64_t, ZlVideoTexture*> created;
  zwp_pointer_constraints_v1* constraints;
  zwp_relative_pointer_manager_v1* relatives;
  // Both only while the mouse is captured.
  zwp_locked_pointer_v1* lock;
  zwp_relative_pointer_v1* relative;
};

static int64_t create(Plugin* self) {
  auto* texture = ZL_VIDEO_TEXTURE(g_object_new(zl_video_texture_get_type(), nullptr));
  texture->registrar = self->textures;
  fl_texture_registrar_register_texture(self->textures, FL_TEXTURE(texture));
  const int64_t id = fl_texture_get_id(FL_TEXTURE(texture));
  self->created[id] = texture;
  rust()->add(id, 0, redraw, texture);
  return id;
}

static void dispose(Plugin* self, int64_t id) {
  const auto found = self->created.find(id);
  if (found == self->created.end()) return;
  rust()->remove(id);
  fl_texture_registrar_unregister_texture(self->textures, FL_TEXTURE(found->second));
  g_object_unref(found->second);
  self->created.erase(found);
}

static GtkWidget* window_of(Plugin* self) {
  FlView* view = fl_plugin_registrar_get_view(self->registrar);
  GtkWidget* window = view == nullptr ? nullptr : gtk_widget_get_toplevel(GTK_WIDGET(view));
  return window != nullptr && gtk_widget_get_realized(window) ? window : nullptr;
}

// On X11 no other program gets keys while this holds. On Wayland GDK asks the desktop to leave its
// shortcuts alone while the window has the focus, which the desktop may refuse.
static gboolean grab_keys(Plugin* self, gboolean on) {
  GtkWidget* window = window_of(self);
  if (window == nullptr) return FALSE;
  GdkSeat* seat = gdk_display_get_default_seat(gtk_widget_get_display(window));
  if (!on) {
    gdk_seat_ungrab(seat);
    return TRUE;
  }
  return gdk_seat_grab(seat, gtk_widget_get_window(window), GDK_SEAT_CAPABILITY_KEYBOARD, TRUE,
                       nullptr, nullptr, nullptr, nullptr) == GDK_GRAB_SUCCESS;
}

static void on_global(void* user, wl_registry* registry, uint32_t name, const char* interface,
                      uint32_t) {
  auto* self = static_cast<Plugin*>(user);
  const auto bind = [&](const wl_interface& wanted) -> void* {
    return strcmp(interface, wanted.name) == 0 ? wl_registry_bind(registry, name, &wanted, 1)
                                               : nullptr;
  };
  if (void* found = bind(zwp_pointer_constraints_v1_interface)) {
    self->constraints = static_cast<zwp_pointer_constraints_v1*>(found);
  } else if (void* found = bind(zwp_relative_pointer_manager_v1_interface)) {
    self->relatives = static_cast<zwp_relative_pointer_manager_v1*>(found);
  }
}

// Without the desktop's own acceleration: the app has one that its user chooses.
static void on_moved(void* user, zwp_relative_pointer_v1*, uint32_t, uint32_t, wl_fixed_t,
                     wl_fixed_t, wl_fixed_t dx, wl_fixed_t dy) {
  const double by[] = {wl_fixed_to_double(dx), wl_fixed_to_double(dy)};
  g_autoptr(FlValue) moved = fl_value_new_float_list(by, 2);
  fl_method_channel_invoke_method(static_cast<Plugin*>(user)->channel, "moved", moved, nullptr,
                                  nullptr, nullptr);
}

// The pointer stays where it is while the window has it, and says how far the mouse went.
// shortcut: on Wayland only, since GTK has no such thing for X11; use XInput2 there when someone
// views from an X11 desktop.
static gboolean capture_mouse(Plugin* self, gboolean on) {
  if (self->lock != nullptr) {
    zwp_locked_pointer_v1_destroy(self->lock);
    zwp_relative_pointer_v1_destroy(self->relative);
    self->lock = nullptr;
    self->relative = nullptr;
  }
  GtkWidget* window = window_of(self);
  if (!on || window == nullptr) return !on;
  GdkDisplay* display = gtk_widget_get_display(window);
  if (!GDK_IS_WAYLAND_DISPLAY(display)) return FALSE;
  if (self->constraints == nullptr) {
    static const wl_registry_listener listener = {on_global, [](void*, wl_registry*, uint32_t) {}};
    wl_display* connection = gdk_wayland_display_get_wl_display(display);
    wl_registry* registry = wl_display_get_registry(connection);
    wl_registry_add_listener(registry, &listener, self);
    wl_display_roundtrip(connection);
    wl_registry_destroy(registry);
  }
  GdkDevice* mouse = gdk_seat_get_pointer(gdk_display_get_default_seat(display));
  if (self->constraints == nullptr || self->relatives == nullptr || mouse == nullptr) return FALSE;
  wl_pointer* pointer = gdk_wayland_device_get_wl_pointer(mouse);
  self->lock = zwp_pointer_constraints_v1_lock_pointer(
      self->constraints, gdk_wayland_window_get_wl_surface(gtk_widget_get_window(window)), pointer,
      nullptr, ZWP_POINTER_CONSTRAINTS_V1_LIFETIME_PERSISTENT);
  self->relative = zwp_relative_pointer_manager_v1_get_relative_pointer(self->relatives, pointer);
  static const zwp_relative_pointer_v1_listener listener = {on_moved};
  zwp_relative_pointer_v1_add_listener(self->relative, &listener, self);
  return TRUE;
}

static void full_screen(Plugin* self, gboolean on) {
  GtkWidget* window = window_of(self);
  if (window == nullptr) return;
  on ? gtk_window_fullscreen(GTK_WINDOW(window)) : gtk_window_unfullscreen(GTK_WINDOW(window));
}

static void on_call(FlMethodChannel*, FlMethodCall* call, gpointer user) {
  auto* self = static_cast<Plugin*>(user);
  const gchar* method = fl_method_call_get_name(call);
  FlValue* argument = fl_method_call_get_args(call);
  const auto is = [method](const char* name) { return strcmp(method, name) == 0; };
  g_autoptr(FlValue) result = nullptr;
  if (is("create")) {
    if (rust() == nullptr) {
      fl_method_call_respond_error(call, "library", "The video library is missing", nullptr,
                                   nullptr);
      return;
    }
    result = fl_value_new_int(create(self));
  } else if (is("dispose")) {
    dispose(self, fl_value_get_int(argument));
  } else if (is("grabKeys")) {
    result = fl_value_new_bool(grab_keys(self, fl_value_get_bool(argument)));
  } else if (is("captureMouse")) {
    result = fl_value_new_bool(capture_mouse(self, fl_value_get_bool(argument)));
  } else if (is("fullScreen")) {
    full_screen(self, fl_value_get_bool(argument));
  } else if (!is("show") && !is("hide")) {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  fl_method_call_respond_success(call, result, nullptr);
}

static void on_destroy(gpointer user) {
  auto* self = static_cast<Plugin*>(user);
  while (!self->created.empty()) dispose(self, self->created.begin()->first);
  capture_mouse(self, FALSE);
  g_object_unref(self->textures);
  g_object_unref(self->registrar);
  delete self;
}

void zl_video_plugin_register_with_registrar(FlPluginRegistrar* registrar) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlTextureRegistrar* textures = fl_plugin_registrar_get_texture_registrar(registrar);
  auto* self = new Plugin{FL_PLUGIN_REGISTRAR(g_object_ref(registrar)),
                          FL_TEXTURE_REGISTRAR(g_object_ref(textures)), nullptr, {},
                          nullptr, nullptr, nullptr, nullptr};
  self->channel = fl_method_channel_new(fl_plugin_registrar_get_messenger(registrar), "zl_video",
                                        FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->channel, on_call, self, on_destroy);
}
