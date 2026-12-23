import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/app_state.dart';
import 'package:zero_link/main.dart';
import 'package:zero_link/ssh/rust_ssh.dart';
import 'package:zero_link/ssh/ssh.dart';
import 'package:zero_link/ssh/terminal.dart';

/// `tools/linux-ssh-test.sh` runs it, against a real sshd and `the_device_of_the_app_test` in
/// rust/src/ssh/tests.rs.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final dir = Platform.environment['SSH_TEST_DIR']!;

  testWidgets('a server and a linked device', (tester) async {
    final state = AppState(
      isMobile: false,
      permissions: const {Permission.terminal},
    );
    await state.start();
    expect(state.startError, isNull);
    state.setLanguage('en');
    final ssh = RustSsh();
    await ssh.begin();
    expect(ssh.problem, isNull);
    await tester.pumpWidget(ZeroLinkApp(state: state, ssh: ssh));

    Future<void> until(String what, bool Function() done) async {
      for (var i = 0; !done(); i++) {
        expect(i, lessThan(300), reason: 'waited in vain for $what');
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> see(Finder finder) =>
        until('$finder', () => finder.evaluate().isNotEmpty);
    Future<void> tap(Finder finder) async {
      await see(finder);
      await tester.ensureVisible(finder.first);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(finder.first);
      await tester.pump(const Duration(milliseconds: 500));
    }

    Finder field(String label) => find.widgetWithText(TextField, label);
    var shots = 0;
    Future<void> shoot(String name) async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final file = '$dir/${++shots}-$name.png';
      final shot = await Process.run('import', ['-window', 'root', file]);
      expect(shot.exitCode, 0, reason: '${shot.stderr}');
    }

    String screen(SshSession session) =>
        LiveTerminal.of(session).terminal.buffer.getText();
    void type(SshSession session, String text) =>
        LiveTerminal.of(session).terminal.textInput('$text\r');
    Future<void> prints(SshSession session, String text) => until(
      '$text on the screen',
      () => screen(session).split('\n').any((line) => line.trim() == text),
    );
    Future<void> connected(SshLink link) => until(
      'the connection, not ${link.state}',
      () => link.state is SshConnected,
    );

    // The device's own key is what this server lets in.
    File('$dir/authorized_keys').writeAsStringSync(ssh.deviceKey!.publicLine);
    final server = await _Server.start(dir);

    await tap(find.text('Servers'));
    await tap(find.text('New server'));
    await tester.enterText(field('Name (optional)'), 'lab');
    await tester.enterText(field('Address'), '127.0.0.1:${server.port}');
    await tester.enterText(
      field('User name'),
      Platform.environment['USER'] ?? 'root',
    );
    await shoot('new-server');
    await tap(find.text('Save and connect'));
    await see(find.text('Trust and connect'));
    final session = ssh.sessions.single;
    final key = File('$dir/host_key.pub').path;
    final real = Process.runSync('ssh-keygen', ['-lf', key]).stdout as String;
    final asked = session.state as SshAskTrust;
    expect(real, contains(asked.fingerprint));
    expect(ssh.knownHosts, isEmpty);
    await shoot('trust');
    await tap(find.text('Trust and connect'));
    await connected(session);
    await until('the known server', () => ssh.knownHosts.isNotEmpty);
    type(session, r'WHO=still-the-same; echo sum-$((20+22))');
    await prints(session, 'sum-42');
    await shoot('terminal');

    server.cut();
    await until('the loss', () => session.state is! SshConnected);
    expect(session.write('lost'), isFalse);
    await shoot('reconnecting');
    await tester.pump(const Duration(seconds: 2));
    server.open = true;
    await connected(session);
    expect((session.state as SshConnected).keeper, SshKeeper.tmux);
    final kept = Directory(dir).listSync().map((e) => e.path);
    expect(kept, contains(matches(r'/tmux-\d+$')));
    type(session, r'echo $WHO');
    await prints(session, 'still-the-same');
    await shoot('returned');

    // Its files: a copy up through the screen.
    final bytes = List.generate(3 << 20, (i) => i * 31 & 255);
    final here = Directory('$dir/here')..createSync();
    final there = Directory('$dir/there')..createSync();
    File('${here.path}/photo.bin').writeAsBytesSync(bytes);
    Future<void> goTo(Finder path, String folder) async {
      await tap(path);
      await tester.enterText(field('Folder'), folder);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> copyUp(String folder, String shot) async {
      final paths = find.byTooltip('Go to a folder');
      await until('both sides', () => paths.evaluate().length == 2);
      await until(
        'both folders',
        () => tester
            .widgetList<IconButton>(
              find.widgetWithIcon(IconButton, Icons.edit_location_alt_outlined),
            )
            .every((button) => button.onPressed != null),
      );
      await tester.pump(const Duration(seconds: 1));
      await goTo(paths.first, here.path);
      await goTo(paths.last, folder);
      await tap(find.text('photo.bin'));
      await tap(find.byTooltip('Upload'));
      final copied = File('$folder/photo.bin');
      await until('the copy', copied.existsSync);
      expect(copied.readAsBytesSync(), bytes);
      await tester.pump(const Duration(seconds: 1));
      await shoot(shot);
    }

    await tap(find.text('Zero Link'));
    await tap(find.text('Files'));
    await tap(find.text('lab').last);
    File('${there.path}/hello.txt').writeAsStringSync('hello from there');
    await copyUp(there.path, 'copied');

    // Read without keeping it, then dragged over with the mouse.
    await tap(find.text('hello.txt'));
    await tap(find.byTooltip('Preview'));
    await see(find.text('hello from there'));
    await shoot('previewed');
    await tap(find.byTooltip('Close'));
    await tester.pump(const Duration(seconds: 1));
    final carry = await tester.startGesture(
      tester.getCenter(find.text('hello.txt')),
      kind: PointerDeviceKind.mouse,
    );
    await carry.moveBy(const Offset(-20, 0));
    await tester.pump();
    await carry.moveTo(tester.getCenter(find.text('photo.bin').first));
    await tester.pump();
    await carry.up();
    final fetched = File('${here.path}/hello.txt');
    await until('the dragged file', fetched.existsSync);
    expect(fetched.readAsStringSync(), 'hello from there');

    // A forward whose port another program has.
    final web = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    web.listen((socket) => socket.add(utf8.encode('hello from behind')));
    Future<void> forward(
      String through,
      int port,
      String line,
      String shot,
    ) async {
      await tap(find.text('Zero Link'));
      await tap(find.text('Port forwarding'));
      await tap(find.text('New forward'));
      await tester.enterText(field('Name (optional)'), 'web through $through');
      await tap(find.text('Choose…'));
      await tap(find.text(through).last);
      await tester.enterText(field('Leads to'), 'localhost:${web.port}');
      await tester.enterText(
        field('Port on this device (optional)'),
        port == 0 ? '' : '$port',
      );
      await tap(find.text('Save'));
      await tap(find.byType(Switch).last);
      final tunnel = ssh.tunnels.last;
      await until('the port', () => tunnel.port != null);
      await see(find.textContaining('${tunnel.port}$line'));
      final socket = await Socket.connect('127.0.0.1', tunnel.port!);
      final heard = <int>[];
      final listening = socket.listen(heard.addAll);
      await until(
        'the answer',
        () => utf8.decode(heard) == 'hello from behind',
      );
      await listening.cancel();
      socket.destroy();
      await shoot(shot);
    }

    final taken = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    await forward(
      'lab',
      taken.port,
      ', because port ${taken.port} is in use here',
      'forwarded',
    );

    // The same with a linked device, which allows nothing at first.
    void allow(String what) => File('$dir/allowed').writeAsStringSync(what);
    await tap(find.text('Zero Link'));
    await tap(find.text('Devices'));
    await state.pair(Platform.environment['PAIRING_URI']!);
    final pc = state.peers.single;
    final place = SshDevice(
      fingerprint: pc.fingerprint,
      name: pc.name,
      os: pc.os,
      kind: pc.kind,
    );
    await tap(find.text('test-pc'));
    await tester.pump(const Duration(seconds: 1));
    // The switch for this device's own terminal says the same.
    final openTerminal = find.ancestor(
      of: find.text('Open a terminal'),
      matching: find.bySubtype<ButtonStyleButton>(),
    );
    expect(openTerminal, findsNothing);
    final refused = ssh.open(place);
    await until('the refusal', () => refused.state is SshEnded);
    expect(
      (refused.state as SshEnded).error,
      contains('The other side does not allow this'),
    );
    await shoot('device-refuses');
    ssh.close(refused);

    allow('terminal files forward');
    await tap(openTerminal);
    final remote = ssh.sessions.last;
    expect(remote.place, isA<SshDevice>());
    await connected(remote);
    type(remote, r'echo linked-$((6*7))');
    await prints(remote, 'linked-42');
    await shoot('device-terminal');
    final linked = Directory('$dir/linked')..createSync();
    await tap(find.text('Zero Link'));
    await tap(find.text('Devices'));
    await tap(find.text('Open files'));
    await copyUp(linked.path, 'device-copied');
    await forward('test-pc', 0, '', 'device-forwarded');

    allow('files');
    await until('the end', () => remote.state is SshEnded);
    await until('the end of the forward', () {
      final last = ssh.tunnels.last;
      return last.state is SshEnded || last.portError != null;
    });
    await shoot('device-taken-back');

    // Everything saved is there for the next start, and nothing in plain text.
    final vault = File('${Platform.environment['SSH_DATA']}/ssh_vault');
    expect(latin1.decode(vault.readAsBytesSync()), isNot(contains('lab')));
    final again = RustSsh();
    await again.begin();
    expect(again.problem, isNull);
    expect(again.hosts.single.name, 'lab');
    // Starting again closes what the start before had open, also on the server.
    await until(
      'the end of the session',
      () =>
          Process.runSync(
            'tmux',
            ['-L', 'zero-link', 'list-sessions'],
            environment: {'TMUX_TMPDIR': dir},
          ).exitCode !=
          0,
    );
  }, timeout: const Timeout(Duration(minutes: 5)));
}

/// A real sshd for each connection, behind a socket that can be cut.
class _Server {
  _Server(this._socket);

  final ServerSocket _socket;
  final _running = <(Socket, Process)>[];
  bool open = true;

  int get port => _socket.port;

  static Future<_Server> start(String dir) async {
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final server = _Server(socket);
    socket.listen((client) async {
      if (!server.open) return client.destroy();
      final sshd = await Process.start('/usr/sbin/sshd', [
        '-i',
        '-f',
        '$dir/sshd_config',
      ]);
      server._running.add((client, sshd));
      client.done.ignore();
      sshd.stdin.done.ignore();
      sshd.stderr.drain<void>().ignore();
      sshd.stdout.listen(client.add, onDone: client.destroy);
      client.listen(
        sshd.stdin.add,
        onDone: sshd.kill,
        onError: (_) => sshd.kill(),
      );
    });
    return server;
  }

  void cut() {
    open = false;
    for (final (socket, sshd) in _running) {
      socket.destroy();
      sshd.kill();
    }
    _running.clear();
  }
}
