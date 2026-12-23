import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xterm2/xterm.dart';
import 'package:zero_link/ssh/typed_line.dart';

/// Typing inside tmux 3.4 and screen, as they answered each key: `[typed, answer]`.
final recorded =
    jsonDecode(File('test/fixtures/tmux.json').readAsStringSync()) as Map;

void main() {
  late List<String> learned;
  late Set<String> typed;

  /// [late] keys are typed before the answer to the first of them is there.
  void replay(String name, {bool torn = false, int late = 0}) {
    learned = [];
    typed = {};
    final terminal = Terminal()..resize(80, 24);
    final line = TypedLine(terminal, learned.add);
    terminal.onOutput = line.sent;
    final answers = <String>[];
    void show(String answer) {
      for (final part in torn ? answer.split('') : [answer]) {
        line.show(part);
      }
      if (line.typed case final now?) typed.add(now);
    }

    var before = '';
    // After Enter, a key for tmux, and what ends less and nano.
    final settled = RegExp('(?:^|\r|[\x01\x02].|q|\x18n)\$');
    for (final [key as String, answer as String] in recorded[name] as List) {
      // Nobody types a command before the prompt is there.
      while (settled.hasMatch(before) && answers.isNotEmpty) {
        show(answers.removeAt(0));
      }
      before += key;
      if (key.isNotEmpty) line.sent(key);
      answers.add(answer);
      if (answers.length > late) show(answers.removeAt(0));
    }
    answers.forEach(show);
  }

  const vim = 'vim -u DEFAULTS deal.txt';
  const expected = {
    // `echo fast` went out in one piece with its Enter, at the bottom: tmux scrolls before it echoes.
    'plain': [
      'echo hi',
      'cat notes.txt',
      'cat notes.txt',
      'pwd',
      'clear',
      'ls /',
      'seq 30',
    ],
    // Without the line that is too long for its pane.
    'split': [
      'echo left',
      'echo right',
      'cat notes.txt',
      'echo low',
      'seq 30',
      'echo bottom',
      'pwd',
      'whoami',
    ],
    'vim': [vim, 'ls'],
    'comments': ['vim -u DEFAULTS ask.sh', 'ls'],
    'less': ['less notes.txt', 'ls'],
    'nano': ['nano new.txt', 'ls'],
    // Known limit: a script that echoes, and asks with what a prompt ends with (`Token? \$ `).
    'sudo': ['sudo -k ls', 'xyzzy', 'ls'],
    'screen': ['echo hi', 'cat notes.txt', 'pwd', vim, 'ls'],
  };

  for (final name in recorded.keys.cast<String>()) {
    test('$name: only the lines of the shell are learned', () {
      replay(name);
      expect(learned, expected[name]);
      expect(typed.join('\n'), isNot(contains('hunter2')));
      expect(typed.join('\n'), isNot(contains('swordfish')));
      replay(name, torn: true);
      expect(learned, expected[name], reason: 'in single letters');
      for (final late in [1, 2, 4]) {
        replay(name, late: late);
        expect(learned, expected[name], reason: '$late keys late');
      }
      // Then much is on its way at Enter: perhaps nothing, but never a half.
      replay(name, late: 14);
      expect(expected[name], containsAll(learned));
    });
  }

  test('what is typed so far is known in a pane too', () {
    replay('split');
    expect(typed, containsAll(['echo ri', 'cat notes.txt ', 'who']));
    expect(typed.where((line) => line.contains('│')), isEmpty);
  });

  test('a prompt of an unusual form is known from outside tmux', () {
    for (final shown in [true, false]) {
      learned = [];
      final terminal = Terminal()..resize(80, 24);
      final line = TypedLine(terminal, learned.add);
      if (shown) {
        line
          ..show('\x1b[?2004hme in home » ')
          ..sent('tmux\r');
      }
      line
        ..show('\r\n\x1b[?1049h\x1b[Hme in home » ')
        ..sent('ls')
        ..show('ls')
        ..sent('\r')
        ..show('\r\n');
      expect(learned, shown ? ['ls'] : isEmpty);
    }
  });
}
