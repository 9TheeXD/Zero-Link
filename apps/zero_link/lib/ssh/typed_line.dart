import 'package:flutter/foundation.dart';
import 'package:xterm2/xterm.dart';

import 'ssh.dart';

/// Where typing began in a full-screen program, and what stood before it in its pane.
typedef _Spot = ({int row, int x, String before});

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

  static final _pasted = RegExp('^\x1b\\[200~([^\x00-\x1f]*)\x1b\\[201~\$');

  /// A line that asks for a secret, if something is typed after it.
  static final _asksSecret = RegExp(
    r':\s*$|password|passphrase|รหัส',
    caseSensitive: false,
  );

  // tmux and screen don't tell which program runs in them, so only what looks like a shell counts.

  /// Editors start a line with `# `, `% ` and `> ` by themselves: there, a prompt has more to it.
  static final _promptEnd = RegExp(
    r'(?:[$❯➜λ]|[^\s#%>][#%>]|^➜ +\S+(?: git:\(\S*\)(?: ✗)?)?) $',
  );
  static final _border = RegExp('[│┃║]');

  /// Keys that leave a shell's line a line. After any other, an editor may be at work.
  static final _lineKeys = RegExp(
    '^(?:[^\x00-\x1f]+|[\b\t\x05\x06\x0b\x0e\x10\x17]|\x15[^\x00-\x1f]*|\x1b[\\[O][A-DFH])\$',
  );

  /// The latest prompt of a shell that marks it.
  String? _prompt;

  _Spot? _spot, _sentSpot;

  /// What was typed here, no matter when, is not a command.
  ({int row, int x})? _off;

  /// The next key is for tmux or screen itself.
  bool _command = false;

  /// The most that was on the line since Enter was pressed, and the column it ended at.
  String _seen = '';
  int _seenTo = 0;

  /// Tells of what goes to the server.
  void sent(String text) {
    // The terminal answers questions of the server, and reports the mouse and the focus.
    if (_writing || _report.hasMatch(text)) return;
    text = _pasted.firstMatch(text)?[1] ?? text;
    final lines = text.startsWith('\x1b[200~') ? [text] : text.split('\r');
    final alt = _terminal.isUsingAltBuffer;
    for (final (i, line) in lines.indexed) {
      if (i > 0) alt ? _enterPane() : _enter();
      if (line.isNotEmpty) alt ? _typeInPane(line) : _type(line);
    }
  }

  void _typeInPane(String text) {
    if (_command) {
      _command = false;
      return;
    }
    if (text == '\x01' || text == '\x02') {
      _forget();
      _command = true;
      return;
    }
    final at = (
      row: _terminal.buffer.absoluteCursorY,
      x: _terminal.buffer.cursorX,
    );
    if (!_lineKeys.hasMatch(text)) {
      _forget();
      _off = text == '\x03' ? null : at;
      return;
    }
    if (_spot == null || _inPane(_spot!) == null) {
      if (_off case final off? when at.row == off.row && at.x >= off.x) return;
      _forget();
      final before = _before(at.row, at.x);
      if (!_isPrompt(before)) {
        _off = at;
        return;
      }
      _spot = (row: at.row, x: at.x, before: before);
      _plain = '';
    }
    _track(text);
  }

  void _enterPane() {
    final spot = _spot;
    if (_sentSpot == null && spot != null && !_moved && _inPane(spot) != null) {
      _sentSpot = spot;
      _sentPlain = _plain;
      _seen = '';
      _seenTo = spot.x;
      _look(spot);
    }
    _forget();
  }

  bool _isPrompt(String before) =>
      !_asksSecret.hasMatch(before) &&
      (_promptEnd.hasMatch(before) ||
          _prompt != null && before.endsWith(_prompt!));

  /// The cells from [from] to [to], with those never written as spaces.
  String _cells(int row, int from, int to) {
    final line = _terminal.buffer.lines[row];
    final end = line.getTrimmedLength(to);
    final text = end > from ? line.getText(from, to) : '';
    return text + ' ' * (to - (end > from ? end : from));
  }

  /// What is left of [x], from the border of the pane.
  String _before(int row, int x) {
    final text = _cells(row, 0, x);
    return text.substring(text.lastIndexOf(_border) + 1);
  }

  /// What was typed at [spot], up to the cursor. Null when that is gone or the cursor elsewhere.
  String? _inPane(_Spot spot) {
    final buffer = _terminal.buffer, x = buffer.cursorX;
    if (buffer.absoluteCursorY != spot.row || x < spot.x) return null;
    return _before(spot.row, spot.x) == spot.before
        ? _cells(spot.row, spot.x, x)
        : null;
  }

  void _look(_Spot spot) {
    final text = _inPane(spot), x = _terminal.buffer.cursorX;
    if (text == null || x < _seenTo) return;
    // With more behind the cursor, this may be a part of the line only.
    if (_sentPlain == null &&
        x < _terminal.viewWidth &&
        _cells(spot.row, x, x + 1).trim().isNotEmpty) {
      return;
    }
    _seen = text;
    _seenTo = x;
  }

  /// Shows an answer to Enter, until the line it was pressed on is done. Returns the rest.
  String _follow(_Spot spot, String text) {
    var shown = 0;
    for (final part in RegExp('[\x00-\x1f]?[^\x00-\x1f]*').allMatches(text)) {
      _terminal.write(part[0]!);
      shown = part.end;
      final here =
          _terminal.isUsingAltBuffer &&
          _before(spot.row, spot.x) == spot.before;
      final same = here && _cells(spot.row, spot.x, _seenTo) == _seen;
      if (!same && here && _sentPlain != null && _seen != _sentPlain) {
        // The echo of a Backspace.
        _seen = '';
        _seenTo = spot.x;
      } else if (!same) {
        _learnPane();
        return text.substring(shown);
      }
      _look(spot);
    }
    // tmux hides the cursor while it draws elsewhere.
    if (_terminal.cursorVisibleMode && _inPane(spot) == null) _learnPane();
    return '';
  }

  void _learnPane() {
    final text = _seen.trimRight(), plain = _sentPlain;
    _sentSpot = null;
    if (plain == null || plain.trimRight() == text) _keep(text);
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
      final before = _cells(buffer.absoluteCursorY, 0, buffer.cursorX);
      if (_asksSecret.hasMatch(before)) {
        _lost = true;
        return;
      }
      if (_terminal.bracketedPasteMode && before.trim().length > 1) {
        _prompt = before.endsWith(' ') ? before : null;
      }
      _start = buffer.currentLine.createAnchor(buffer.cursorX);
      _plain = '';
    }
    _track(text);
  }

  void _track(String text) {
    if (_back.hasMatch(text)) _moved = true;
    if (text == '\x05' || text == '\x15') _moved = false;
    if (text.startsWith('\x15')) {
      _plain = '';
      text = text.substring(1);
    }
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
    _spot = null;
    _off = null;
    _plain = null;
    _lost = _moved = _command = false;
  }

  /// Shows [text]. The first line break after Enter tells that the line was echoed in full.
  void show(String text) {
    _writing = true;
    final alt = _terminal.isUsingAltBuffer;
    if (_sentSpot case final spot?) text = _follow(spot, text);
    final end = _waiting && !alt ? text.indexOf('\n') : -1;
    if (end >= 0) {
      _terminal.write(text.substring(0, end));
      _learn();
      text = text.substring(end);
    }
    _terminal.write(text);
    if (_terminal.isUsingAltBuffer != alt) {
      _forget();
      _waiting = false;
      _sent = null;
      _sentSpot = null;
    } else if (!alt && _terminal.bracketedPasteMode) {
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
    if (plain.isNotEmpty &&
        (text.length < plain.trimRight().length || text[0] != plain[0])) {
      return;
    }
    _keep(text);
  }

  void _keep(String text) {
    if (text.isEmpty ||
        text.startsWith(' ') ||
        text.length > 1000 ||
        _secret.hasMatch(text)) {
      return;
    }
    _onCommand(text);
  }

  /// Commands that show a secret, and passwords shown as stars.
  static final _secret = RegExp(
    [
      r'^[*•]+$',
      r'\b(?:mysql|mariadb)\S*\s(?:.*\s)?-p\S',
      r'--(?:password|token)[= ]\S',
      r'(?:token|secret|password)\w*=\S',
      r'authorization:',
      r'://[^\s/@]*:[^\s/@]+@',
      r'\bsshpass\b',
    ].join('|'),
    caseSensitive: false,
  );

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
    if (_spot case final spot?) {
      final text = _moved ? null : _inPane(spot);
      if (text == null || _sentSpot != null) return null;
      return _plain == null || _plain!.startsWith(text) ? text : null;
    }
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
