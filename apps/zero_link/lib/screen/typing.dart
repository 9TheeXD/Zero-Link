import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ssh/key_bar.dart' show BarKey;
import '../ssh/terminal.dart' show Sticky;
import 'remote_screen.dart';

/// Keys of a real keyboard go as they are, for the other device's own layout.
KeyEventResult sendKey(RemoteScreen screen, KeyEvent event) {
  final usage = event.physicalKey.usbHidUsage;
  if (usage >> 16 != 0x07) return KeyEventResult.ignored;
  screen.pressKey(usage & 0xffff, event is! KeyUpEvent);
  return KeyEventResult.handled;
}

/// Unseen, it takes what the on-screen keyboard writes and passes it on once it is finished.
class TypingField extends StatefulWidget {
  const TypingField({super.key, required this.screen, required this.focus});

  final RemoteScreen screen;
  final FocusNode focus;

  @override
  State<TypingField> createState() => _TypingFieldState();
}

class _TypingFieldState extends State<TypingField> {
  /// Something to delete, or Backspace would not be told.
  static const _filler = '\u200b\u200b';
  static const _empty = TextEditingValue(
    text: _filler,
    selection: TextSelection.collapsed(offset: _filler.length),
  );

  final _text = TextEditingController.fromValue(_empty);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _changed(String _) {
    final value = _text.value;
    if (value.composing.isValid && !value.composing.isCollapsed) return;
    final text = value.text.replaceAll('\u200b', '');
    if (text.isNotEmpty) {
      widget.screen.type(text);
    } else if (value.text.length < _filler.length) {
      widget.screen.tapKey(Keys.backspace);
    }
    if (value.text != _filler) _text.value = _empty;
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: 1,
      height: 1,
      child: Opacity(
        opacity: 0,
        child: Focus(
          canRequestFocus: false,
          onKeyEvent: (_, event) => sendKey(widget.screen, event),
          child: TextField(
            controller: _text,
            focusNode: widget.focus,
            onChanged: _changed,
            // Words would wait for a space before they are finished.
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            maxLines: null,
            showCursor: false,
            enableInteractiveSelection: false,
            decoration: null,
          ),
        ),
      ),
    ),
  );
}

/// The keys an on-screen keyboard lacks.
class ScreenKeys extends StatelessWidget {
  const ScreenKeys(this.screen, {super.key});

  final RemoteScreen screen;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    Widget modifier(String label, int usage) => BarKey(
      label: label,
      held: screen.sticky[usage] ?? Sticky.off,
      onTap: () => screen.tapModifier(usage),
    );
    Widget key(String label, int usage, [IconData? icon]) =>
        _Repeating(label, icon, () => screen.tapKey(usage));
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        children: [
          key('Esc', Keys.escape),
          key('Tab', Keys.tab),
          modifier('Ctrl', Keys.control),
          modifier('Alt', Keys.alt),
          modifier('Shift', Keys.shift),
          modifier('Win', Keys.win),
          key(l10n.keyLeft, Keys.left, Icons.keyboard_arrow_left),
          key(l10n.keyDown, Keys.down, Icons.keyboard_arrow_down),
          key(l10n.keyUp, Keys.up, Icons.keyboard_arrow_up),
          key(l10n.keyRight, Keys.right, Icons.keyboard_arrow_right),
          key('Del', Keys.delete),
          for (var i = 0; i < 12; i++) key('F${i + 1}', Keys.f1 + i),
        ],
      ),
    );
  }
}

/// Presses once per tap, and again and again while held.
class _Repeating extends StatefulWidget {
  const _Repeating(this.label, this.icon, this.press);

  final String label;
  final IconData? icon;
  final VoidCallback press;

  @override
  State<_Repeating> createState() => _RepeatingState();
}

class _RepeatingState extends State<_Repeating> {
  Timer? _timer;

  void _stop() => _timer?.cancel();

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    excludeFromSemantics: true,
    onLongPressStart: (_) {
      widget.press();
      _timer = Timer.periodic(
        const Duration(milliseconds: 60),
        (_) => widget.press(),
      );
    },
    onLongPressEnd: (_) => _stop(),
    onLongPressCancel: _stop,
    child: BarKey(label: widget.label, icon: widget.icon, onTap: widget.press),
  );
}
