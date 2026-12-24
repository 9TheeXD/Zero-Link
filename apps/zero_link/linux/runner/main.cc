#include <dlfcn.h>

#include "my_application.h"

int main(int argc, char** argv) {
  g_autoptr(MyApplication) app = my_application_new();
  const int status = g_application_run(G_APPLICATION(app), argc, argv);
  // The router would keep its port open for some minutes. Takes 1.5 seconds at
  // most, and nothing in a second copy, which never loaded this.
  void* rust = dlopen("librust_lib_zero_link.so", RTLD_LAZY | RTLD_NOLOAD);
  if (rust != nullptr) {
    auto quit = reinterpret_cast<void (*)()>(dlsym(rust, "zero_link_quit"));
    if (quit != nullptr) quit();
  }
  return status;
}
