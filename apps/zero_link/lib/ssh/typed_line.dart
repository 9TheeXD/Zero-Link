import 'package:flutter/foundation.dart';
import 'package:xterm2/xterm.dart';

import 'ssh.dart';

/// Reads the command line back from the screen, so Tab and arrow-up are seen as the shell shows
/// them, and a password, which no server echoes, is never seen at all.
class TypedLine {
  TypedLine(this._terminal, this._onCommand);

  final Terminal _terminal;
  final ValueChanged<String> _onCommand;

  /// Where typing began, and where it had begun when Enter was pressed.
  CellAnchor? _start, _sent;

  /// The server has not answered Enter yet: its echo of the line may still be on the way.
  bool _waiting = false;

  /// This line began where no prompt was in sight, so its start is unknown.
  bool _lost = false;

  /// The cursor may be inside the text, or in a search.
  bool _moved = false;
  bool _writing = false;

  /// Shells switch bracketed paste on for their own line only. Seen once, it is asked for.
  bool _marksPrompt = false;

  /// What was typed, while that is plain text. The line on the screen is at least as long.
  String? _plain, _sentPlain;

  static final _report = RegExp('^\x1b\\[(?:[IOM<]|\\?)');
  static final _back = RegExp('^(?:[\x01\x02\x10\x12]|\x1b(?:[\\[O][DH]|b))');

  /// Tells of what goes to the server.
  void sent(String text) {
    // The terminal answers questions of the server, and reports the mouse and the focus.
    if (_writing || _report.hasMatch(text)) return;
    if (_terminal.isUsingAltBuffer) return _forget();
    final lines = text.startsWith('\x1b[200~') ? [text] : text.split('\r');
    for (final (i, line) in lines.indexed) {
      if (i > 0) _enter();
      if (line.isNotEmpty) _type(line);
    }
  }

  void _type(String text) {
    switch (text) {
      case '\n':
        return _enter();
      case '\x03' || '\x04' || '\x1a' || '\x1c':
        // The shell starts a new line.
        _forget();
        _waiting = true;
        return;
      case '\x0c':
        _forget();
        _lost = true;
        return;
    }
    if (_lost) return;
    final buffer = _terminal.buffer;
    if (_start == null) {
      if (_waiting ||
          buffer.cursorX == 0 ||
          _marksPrompt && !_terminal.bracketedPasteMode) {
        _lost = true;
        return;
      }
      _start = buffer.currentLine.createAnchor(buffer.cursorX);
      _plain = '';
    }
    if (_back.hasMatch(text)) _moved = true;
    if (text == '\x05' || text == '\x15') _moved = false;
    if (text == '\x7f' && (_plain?.isNotEmpty ?? false)) {
      final last = _plain!.codeUnitAt(_plain!.length - 1);
      // A letter with marks may go in one step or in several.
      _plain = last < 0x7f ? _plain!.substring(0, _plain!.length - 1) : null;
    } else if (text.codeUnits.any((c) => c < 0x20 || c == 0x7f)) {
      _plain = null;
    } else if (_plain != null) {
      _plain = _plain! + text;
    }
  }

  void _enter() {
    if (!_waiting) {
      _sent = _start;
      _sentPlain = _plain;
      _start = null;
    }
    _forget();
    _waiting = true;
  }

  void _forget() {
    _start?.dispose();
    _start = null;
    _plain = null;
    _lost = _moved = false;
  }

  /// Shows [text]. The first line break after Enter tells that the line was echoed in full.
  void show(String text) {
    _writing = true;
    final end = _waiting ? text.indexOf('\n') : -1;
    if (end >= 0) {
      _terminal.write(text.substring(0, end));
      _learn();
      text = text.substring(end);
    }
    _terminal.write(text);
    if (_terminal.isUsingAltBuffer) {
      _waiting = false;
      _sent = null;
    } else if (_terminal.bracketedPasteMode) {
      _marksPrompt = true;
    }
    _writing = false;
  }

  void _learn() {
    final sent = _sent, plain = _sentPlain ?? '';
    _sent = null;
    _waiting = false;
    if (sent == null) return;
    final text = _read(sent, toCursor: false)?.trimRight() ?? '';
    sent.dispose();
    final hidden = RegExp(r'^[*•]+$').hasMatch(text);
    if (text.isEmpty || text.startsWith(' ') || text.length > 1000 || hidden) {
      return;
    }
    if (plain.isNotEmpty &&
        (text.length < plain.trimRight().length || text[0] != plain[0])) {
      return;
    }
    _onCommand(text);
  }

  /// Null when the cursor is not on the line, however many rows it takes, that [from] is on.
  String? _read(CellAnchor from, {required bool toCursor}) {
    if (!from.attached || _terminal.isUsingAltBuffer) return null;
    final buffer = _terminal.buffer, lines = buffer.lines;
    final start = from.offset;
    var last = start.y;
    while (last + 1 < lines.length && lines[last + 1].isWrapped) {
      last++;
    }
    final cursor = buffer.absoluteCursorY;
    if (cursor < start.y || cursor > last) return null;
    if (toCursor) last = cursor;
    final text = StringBuffer();
    for (var y = start.y; y <= last; y++) {
      text.write(
        lines[y].getText(
          y == start.y ? start.x : 0,
          toCursor && y == last ? buffer.cursorX : null,
        ),
      );
    }
    final line = text.toString();
    final full =
        lines[last].getTrimmedLength() >= _terminal.viewWidth - 2 && !toCursor;
    // Some prompts write on the right edge too.
    final gap = full ? RegExp(r'^(.*\S) {4,}\S').firstMatch(line) : null;
    return gap?[1] ?? line;
  }

  /// What was typed so far, as the server shows it. Null when that is not known.
  String? get typed {
    final start = _start;
    if (start == null || _waiting || _moved) return null;
    return _read(start, toCursor: true);
  }

  /// What to send so that the line reads [command].
  String complete(String command) {
    final now = typed ?? '';
    return command.startsWith(now)
        ? command.substring(now.length)
        : '\x15$command';
  }
}

/// Commands run before that fit what is typed: those that start with it, then those that hold it,
/// then those with its letters in order. In each, [place] before others and the latest first.
List<String> suggestions(
  String typed,
  List<SshRan> history,
  String place, {
  int limit = 8,
}) {
  final wanted = typed.trimRight().toLowerCase();
  if (wanted.isEmpty) return const [];
  final best = <String, (int, int)>{};
  for (final (age, ran) in history.indexed) {
    if (ran.text == typed) continue;
    final text = ran.text.toLowerCase();
    final fit = text.startsWith(wanted)
        ? 0
        : wanted.length > 1 && text.contains(wanted)
        ? 1
        : wanted.length > 2 && _holdsInOrder(text, wanted)
        ? 2
        : null;
    if (fit == null) continue;
    final rank = (fit * 2 + (ran.place == place ? 0 : 1), age);
    final known = best[ran.text];
    if (known == null || rank.$1 < known.$1) best[ran.text] = rank;
  }
  final found = best.keys.toList()
    ..sort((a, b) {
      final x = best[a]!, y = best[b]!;
      return x.$1 != y.$1 ? x.$1 - y.$1 : x.$2 - y.$2;
    });
  return found.take(limit).toList();
}

bool _holdsInOrder(String text, String letters) {
  var at = 0;
  for (var i = 0; i < text.length && at < letters.length; i++) {
    if (text[i] == letters[at]) at++;
  }
  return at == letters.length;
}
