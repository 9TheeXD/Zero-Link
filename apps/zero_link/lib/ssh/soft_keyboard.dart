import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm2/xterm.dart' show TerminalKey;

import 'terminal.dart';

/// Sends what the on-screen keyboard writes as it is written, also the word it still composes.
///
/// The terminal package waits until a word is done, but Android tells of Enter before that: the
/// shell got an empty line, and the command one Enter late.
// shortcut: Chinese and Japanese reach the shell as they are spelled and are then replaced, fine
// at a prompt; hold them back once somebody writes them in an editor.
class SoftKeyboard with TextInputClient {
  SoftKeyboard(this._live, {required this.onInput, required this.onPaste});

  final LiveTerminal _live;
  final VoidCallback onInput;

  /// Told of several lines, which the keyboard's own clipboard can write at once.
  final ValueChanged<String> onPaste;

  TextInputConnection? _connection;

  /// Keyboards don't tell of a backspace where nothing is left to delete.
  static const _empty = TextEditingValue(
    text: '  ',
    selection: TextSelection.collapsed(offset: 2),
  );

  /// It is not cleared after each word: a letter typed before the keyboard hears of that would
  /// bring the whole word a second time.
  TextEditingValue _value = _empty;

  void open(BuildContext context) {
    if (_connection?.attached != true) {
      _value = _empty;
      _connection = TextInput.attach(
        this,
        TextInputConfiguration(
          viewId: View.of(context).viewId,
          inputType: TextInputType.emailAddress,
          inputAction: TextInputAction.newline,
          keyboardAppearance: Theme.of(context).brightness,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          smartDashesType: SmartDashesType.disabled,
          smartQuotesType: SmartQuotesType.disabled,
        ),
      )..setEditingState(_empty);
    }
    _connection!.show();
  }

  void close() {
    _connection?.close();
    _connection = null;
  }

  @override
  void updateEditingValue(TextEditingValue value) {
    final before = _value.text.runes.toList();
    final after = value.text.runes.toList();
    _value = value;
    onInput();
    var same = 0;
    while (same < min(before.length, after.length) &&
        before[same] == after[same]) {
      same++;
    }
    var added = String.fromCharCodes(after.skip(same));
    var gone = before.length - same;
    if (gone == 1 && before.last == 0x20 && added == '. ') {
      // Two spaces make a full stop in a message, not in a command.
      gone = 0;
      added = ' ';
    }
    final typed = before.length - _empty.text.length;
    for (var i = min(gone, max(typed, 1)); i > 0; i--) {
      _live.key(TerminalKey.backspace);
    }
    final lines = added.split('\n');
    if (lines.length > 2 || lines.length == 2 && lines.last.isNotEmpty) {
      onPaste(added);
    } else {
      if (lines.first.isNotEmpty) _live.write(lines.first);
      if (lines.length == 2) _live.key(TerminalKey.enter);
    }
    final idle = !value.composing.isValid || value.composing.isCollapsed;
    if (!value.text.startsWith(_empty.text) || idle && after.length > 1000) {
      _value = _empty;
      _connection?.setEditingState(_empty);
    }
  }

  @override
  void performAction(TextInputAction action) {
    // iOS tells of Enter here and writes the line break too, which is the one that counts.
    if (action == TextInputAction.newline &&
        defaultTargetPlatform == TargetPlatform.iOS) {
      return;
    }
    onInput();
    _live.key(TerminalKey.enter);
  }

  @override
  void connectionClosed() => _connection = null;

  @override
  TextEditingValue get currentTextEditingValue => _value;

  @override
  AutofillScope? get currentAutofillScope => null;

  @override
  void performPrivateCommand(String action, Map<String, dynamic> data) {}

  @override
  void updateFloatingCursor(RawFloatingCursorPoint point) {}

  @override
  void showAutocorrectionPromptRect(int start, int end) {}
}
