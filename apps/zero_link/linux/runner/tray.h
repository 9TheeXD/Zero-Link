#ifndef RUNNER_TRAY_H_
#define RUNNER_TRAY_H_

#include <flutter_linux/flutter_linux.h>

// Puts the app's icon next to the clock as soon as Dart says what its menu
// reads. While it is there, closing |window| only hides it. Call this before
// |view| is realized: Flutter has an answer of its own to a closed window.
void tray_attach(GtkWindow* window, FlView* view);

#endif  // RUNNER_TRAY_H_
