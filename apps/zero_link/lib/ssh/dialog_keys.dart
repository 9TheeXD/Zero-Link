import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Escape closes a dialog and Enter is its main button, wherever the focus is. A button that has the
/// focus itself keeps its Enter, and a field of several lines takes Ctrl+Enter.
class DialogKeys extends StatelessWidget {
  const DialogKeys({
    super.key,
    required this.onEnter,
    this.autofocus = true,
    required this.child,
  });

  final VoidCallback? onEnter;

  /// Off when a field in it takes the focus.
  final bool autofocus;
  final Widget child;

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          Navigator.pop(context),
      for (final apple in [false, true])
        SingleActivator(
          LogicalKeyboardKey.enter,
          control: !apple,
          meta: apple,
        ): () =>
            onEnter?.call(),
    },
    child: Focus(
      autofocus: autofocus,
      skipTraversal: true,
      onKeyEvent: (node, event) {
        final enter =
            event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter);
        if (!enter || !node.hasPrimaryFocus) return KeyEventResult.ignored;
        onEnter?.call();
        return KeyEventResult.handled;
      },
      child: child,
    ),
  );
}
