import 'package:flutter_test/flutter_test.dart';
import 'package:xterm2/xterm.dart';
import 'package:zero_link/ssh/ssh.dart';
import 'package:zero_link/ssh/typed_line.dart';

void main() {
  late Terminal terminal;
  late TypedLine line;
  late List<String> learned;

  setUp(() {
    learned = [];
    terminal = Terminal()..resize(40, 10);
    line = TypedLine(terminal, learned.add);
    terminal.onOutput = line.sent;
  });

  const prompt = '\x1b[?2004hme@srv:~\$ ';
  const run = '\x1b[?2004l\r\n';

  /// Types as a shell shows it, letter by letter.
  void type(String text) {
    for (final letter in text.split('')) {
      line.sent(letter);
      line.show(letter);
    }
  }

  void enter([String answer = run]) {
    line.sent('\r');
    line.show(answer);
  }

  test('a command is learned once its line is finished', () {
    line.show(prompt);
    type('tmux ls');
    expect(line.typed, 'tmux ls');
    expect(learned, isEmpty);
    enter('${run}no server running\r\n$prompt');
    expect(learned, ['tmux ls']);
    expect(line.typed, isNull);
    enter();
    expect(learned, ['tmux ls']);
  });

  test('Tab, arrow-up and Backspace count as the shell shows them', () {
    line.show(prompt);
    type('cat no');
    line
      ..sent('\t')
      ..show('tes.txt ');
    enter('$run$prompt');
    line
      ..sent('\x1b[A')
      ..show('cat notes.txt ');
    enter('$run$prompt');
    type('lss');
    line
      ..sent('\x7f')
      ..show('\b\x1b[K');
    enter();
    expect(learned, ['cat notes.txt', 'cat notes.txt', 'ls']);
  });

  group('a password', () {
    test('is not echoed, so it is not there to learn', () {
      line.show('\$ ');
      type('sudo ls');
      enter('\r\n[sudo] password for me: ');
      for (final letter in 'hunter2'.split('')) {
        line.sent(letter);
        expect(line.typed, isNull);
      }
      enter('\r\nnotes.txt\r\n\$ ');
      type('pwd');
      enter('\r\n');
      expect(learned, ['sudo ls', 'pwd']);
    });

    test('shown as stars is not learned either', () {
      line.show('\$ login\r\nPassword: ');
      for (final letter in 'hunter2'.split('')) {
        line
          ..sent(letter)
          ..show('*');
      }
      enter('\r\n');
      expect(learned, isEmpty);
    });

    test('is not learned where a shell marks its prompt and this is none', () {
      line.show(prompt);
      type('./ask.sh');
      // A careless script that echoes what is typed.
      enter('${run}Password: ');
      type('hunter2');
      expect(line.typed, isNull);
      enter('\r\n$prompt');
      type('ls');
      enter();
      expect(learned, ['./ask.sh', 'ls']);
    });

    test('is not learned from a script that echoes it', () {
      for (final asks in [
        'Password: ',
        'PIN:',
        'New passphrase> ',
        'รหัสผ่าน \$ ',
      ]) {
        line.show('\$ ');
        type('./ask.sh');
        enter('\r\n$asks');
        type('hunter2');
        expect(line.typed, isNull);
        enter('\r\n');
      }
      expect(learned.toSet(), {'./ask.sh'});
    });

    test('in plain sight in a command is not learned', () {
      const secret = [
        'mysql -u root -phunter2 shop',
        'mysqldump --password=hunter2 shop',
        'deploy --token=abc',
        'curl -H "Authorization: Bearer abc" https://a.example',
        'git clone https://me:hunter2@git.example/x',
        'export GH_TOKEN=abc',
        'AWS_SECRET_ACCESS_KEY=abc aws s3 ls',
        'export db_password=abc',
        'sshpass -f x ssh a',
      ];
      const plain = [
        'mysql -u root -p shop',
        'mkdir -p a/b',
        'ssh -p 2200 me@srv',
        'curl http://a.example:8080/x',
        'cat password.txt',
      ];
      for (final command in [...secret, ...plain]) {
        terminal.resize(80, 10);
        line.show(prompt);
        type(command);
        enter();
      }
      expect(learned, plain);
    });

    test('typed ahead of its question is not learned', () {
      line.show('\$ ');
      type('sudo ls');
      line.sent('\r');
      for (final letter in 'hunter2'.split('')) {
        line.sent(letter);
      }
      line
        ..sent('\r')
        ..show('\r\nhunter2\r\n[sudo] password for me: \r\n\$ ');
      expect(learned, ['sudo ls']);
    });
  });

  test('on a slow link the line is read when all of it has come back', () {
    line.show(prompt);
    line
      ..sent('systemctl restart web')
      ..show('syst')
      ..sent('\r')
      ..show('emctl res');
    expect(learned, isEmpty);
    line.show('tart web$run');
    expect(learned, ['systemctl restart web']);
  });

  test('half a line is not learned when something else breaks it', () {
    line.show(prompt);
    line
      ..sent('rm -rf old')
      ..show('rm -r')
      ..sent('\r')
      ..show('\r\nBroadcast message from root\r\n');
    expect(learned, isEmpty);
  });

  test('wrapped lines are one command, also after the window changed', () {
    const long = 'rsync -av --delete /srv/app/releases/current backup:/srv/app';
    line.show(prompt);
    type(long);
    expect(line.typed, long);
    enter('$run$prompt');
    type(long);
    terminal.resize(30, 10);
    enter();
    expect(learned, [long, long]);
  });

  test('Thai is read as it was typed', () {
    line.show(prompt);
    type('cat น้ำที่ผู้ใช้.txt');
    expect(line.typed, 'cat น้ำที่ผู้ใช้.txt');
    enter();
    expect(learned, ['cat น้ำที่ผู้ใช้.txt']);
  });

  test('nothing in a full-screen program, nor after a space', () {
    line.show(prompt);
    type(' export TOKEN=secret');
    enter('$run$prompt');
    type('vim x');
    enter('$run\x1b[?1049h\x1b[H~ ');
    type(':wq');
    expect(line.typed, isNull);
    enter('\r\n');
    line.show('\x1b[?1049l$prompt');
    type('ls');
    enter();
    expect(learned, ['vim x', 'ls']);
  });

  test('Ctrl+C drops the line, and a clock on the right is not part of it', () {
    line.show(prompt);
    type('oops');
    line
      ..sent('\x03')
      ..show('^C\r\n$prompt\x1b[s\x1b[30G12:30:01 \x1b[u');
    type('ls');
    enter();
    expect(learned, ['ls']);
  });

  test('answers of the terminal and mouse reports are not typing', () {
    line.show('$prompt\x1b[6n');
    line.sent('\x1b[I');
    line.sent('\x1b[<0;3;4M');
    expect(line.typed, isNull);
    type('ls');
    enter();
    expect(learned, ['ls']);
  });

  test('suggestions: starts first, then this host, then the latest', () {
    SshRan ran(String text, [String place = 'a']) => (text: text, place: place);
    final history = [
      ran('tmux', 'b'),
      ran('tmux ls'),
      ran('man tmux'),
      ran('tmux ls', 'b'),
      ran('tail -f mux.log'),
      ran('ls'),
      ran('tmux attach'),
    ];
    expect(suggestions('tmu', history, 'a'), [
      'tmux ls',
      'tmux attach',
      'tmux',
      'man tmux',
      'tail -f mux.log',
    ]);
    expect(suggestions('', history, 'a'), isEmpty);
    // Must not take forever on a line of the same letter.
    expect(suggestions('${'a' * 40}b', [ran('a' * 900)], 'a'), isEmpty);
    expect(suggestions('tmux ls', history, 'a'), isEmpty);
  });

  test('taking one adds what is missing, or replaces the line', () {
    line.show(prompt);
    type('tmu');
    expect(line.complete('tmux ls'), 'x ls');
    expect(line.complete('man tmux'), '\x15man tmux');
  });
}
