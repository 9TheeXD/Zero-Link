#include "tray.h"

#include <dlfcn.h>

namespace {

// All for the one window there is, for as long as the app runs.
GtkWindow* window;
FlMethodChannel* channel;
GtkWidget* open_item;
GtkWidget* quit_item;
// A tray holds the icon now. Without one a hidden window would be lost.
gboolean shown = FALSE;

// Not every system has the library, so the app does not link to it.
template <typename Function>
Function Find(void* library, const char* name) {
  return reinterpret_cast<Function>(dlsym(library, name));
}

void OnConnection(GObject* icon, gboolean connected, gpointer) {
  shown = connected;
  if (!shown && !gtk_widget_get_visible(GTK_WIDGET(window))) {
    gtk_window_present(window);
  }
  g_autoptr(FlValue) value = fl_value_new_bool(shown);
  fl_method_channel_invoke_method(channel, "shown", value, nullptr, nullptr,
                                  nullptr);
}

gboolean OnClose(GtkWidget* widget, GdkEvent*, gpointer) {
  if (!shown) return FALSE;
  gtk_widget_hide(widget);
  return TRUE;
}

GtkWidget* AddItem(GtkWidget* menu, GCallback run, gpointer data) {
  GtkWidget* item = gtk_menu_item_new();
  g_signal_connect_swapped(item, "activate", run, data);
  gtk_menu_shell_append(GTK_MENU_SHELL(menu), item);
  gtk_widget_show(item);
  return item;
}

void AddIcon() {
  void* library = dlopen("libayatana-appindicator3.so.1", RTLD_NOW);
  if (library == nullptr) return;
  auto create = Find<GObject* (*)(const char*, const char*, int)>(
      library, "app_indicator_new");
  auto set_status =
      Find<void (*)(GObject*, int)>(library, "app_indicator_set_status");
  auto set_menu =
      Find<void (*)(GObject*, GtkMenu*)>(library, "app_indicator_set_menu");
  auto set_title =
      Find<void (*)(GObject*, const char*)>(library, "app_indicator_set_title");
  if (!create || !set_status || !set_menu || !set_title) return;

  GtkWidget* menu = gtk_menu_new();
  open_item = AddItem(menu, G_CALLBACK(gtk_window_present), window);
  quit_item = AddItem(menu, G_CALLBACK(g_application_quit),
                      g_application_get_default());

  // The unpacked .tar.gz has no icon in the theme.
  g_autofree gchar* self = g_file_read_link("/proc/self/exe", nullptr);
  g_autofree gchar* dir = g_path_get_dirname(self ? self : "");
  g_autofree gchar* file = g_build_filename(
      dir, "data", "flutter_assets", "assets", "icon", "icon.png", nullptr);
  const char* icon_name =
      gtk_icon_theme_has_icon(gtk_icon_theme_get_default(), "zero-link")
          ? "zero-link"
          : file;
  GObject* icon = create("zero-link", icon_name, 1 /* communications */);
  g_signal_connect(icon, "connection-changed", G_CALLBACK(OnConnection),
                   nullptr);
  set_title(icon, "Zero Link");
  set_menu(icon, GTK_MENU(menu));
  set_status(icon, 1 /* active */);
}

void OnMethod(FlMethodChannel*, FlMethodCall* call, gpointer) {
  if (g_str_equal(fl_method_call_get_name(call), "open")) {
    gtk_window_present(window);
    fl_method_call_respond_success(call, nullptr, nullptr);
    return;
  }
  FlValue* labels = fl_method_call_get_args(call);
  if (open_item == nullptr) AddIcon();
  if (open_item != nullptr) {
    gtk_menu_item_set_label(
        GTK_MENU_ITEM(open_item),
        fl_value_get_string(fl_value_get_list_value(labels, 0)));
    gtk_menu_item_set_label(
        GTK_MENU_ITEM(quit_item),
        fl_value_get_string(fl_value_get_list_value(labels, 1)));
  }
  fl_method_call_respond_success(call, nullptr, nullptr);
}

}  // namespace

void tray_attach(GtkWindow* for_window, FlView* view) {
  window = for_window;
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "zero_link/tray", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, OnMethod, nullptr,
                                            nullptr);
  g_signal_connect(window, "delete-event", G_CALLBACK(OnClose), nullptr);
}
