import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/ssh/ssh.dart';

import 'fakes.dart';

void main() {
  useFakes();
  late FakeSsh ssh;
  setUp(() => ssh = FakeSsh());

  Finder field(String label) => find.widgetWithText(TextField, label);

  Future<void> open(WidgetTester tester, String section) async {
    await pumpApp(tester, desktop, ssh: ssh);
    await tester.tap(find.text(section).first);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  group('snippets', () {
    testWidgets('are saved, and named after the command', (tester) async {
      await open(tester, 'Saved commands');
      await tap(tester, find.text('New command'));
      await tap(tester, find.text('Save'));
      expect(find.text('Type a command'), findsOneWidget);
      await tester.enterText(field('Command'), 'df -h\n');
      await tap(tester, find.text('Run it right away'));
      await tap(tester, find.text('Save'));
      final saved = ssh.snippets.single;
      expect((saved.name, saved.text, saved.run), ('df -h', 'df -h', true));
    });

    testWidgets('go to the terminal, with Enter only when they say so', (
      tester,
    ) async {
      ssh.snippets.addAll(const [
        SshSnippet(id: '1', name: 'Disk', text: 'df -h', run: true),
        SshSnippet(id: '2', name: 'Wipe', text: 'rm -r /tmp/x'),
      ]);
      final session = ssh.open(ssh.hosts.first);
      session.print(r'$ ');
      await pumpApp(tester, desktop, ssh: ssh);
      await tester.tap(find.text('web-1').first);
      await tester.pumpAndSettle();
      session.said.clear();
      await tap(tester, find.byTooltip('Saved commands'));
      await tap(tester, find.text('Wipe'));
      expect(session.typed, 'rm -r /tmp/x');
      session.said.clear();
      await tap(tester, find.byTooltip('Saved commands'));
      await tap(tester, find.text('Disk'));
      expect(session.typed, 'df -h\r');
    });
  });

  group('keychain', () {
    testWidgets('makes a key and offers its public line', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await open(tester, 'Keys');
      await tap(tester, find.text('New key'));
      await tester.enterText(field('Name'), 'work');
      await tap(tester, find.text('Create'));
      final key = ssh.keys.last;
      expect(find.text(key.publicLine), findsOneWidget);
      await tap(tester, find.byTooltip('Copy the public key').last);
      expect(copied, key.publicLine);
      expect(find.byTooltip('Copied'), findsOneWidget);
    });

    testWidgets('asks for the passphrase of a pasted key', (tester) async {
      ssh.passphrase = 'hunter2';
      await open(tester, 'Keys');
      await tap(tester, find.text('Import a key'));
      await tester.enterText(field('Name'), 'old');
      await tester.enterText(field('Private key text'), 'PEM');
      await tap(tester, find.text('Import'));
      expect(find.textContaining('needs its passphrase'), findsOneWidget);
      await tester.enterText(field('Passphrase'), 'hunter2');
      await tap(tester, find.text('Import'));
      expect(ssh.keys.last.name, 'old');
      expect(find.text('PEM'), findsNothing);
    });

    testWidgets('names who uses a key before it is deleted', (tester) async {
      expect(ssh.usersOf(ssh.keys.single), ['pg-main', 'Production']);
      await open(tester, 'Keys');
      await tap(tester, find.text('laptop'));
      await tap(tester, find.text('Delete'));
      expect(
        find.textContaining('Used by pg-main, Production\n'),
        findsOneWidget,
      );
      await tap(tester, find.text('Delete').last);
      expect(ssh.keys, isEmpty);
      expect(find.text('laptop'), findsNothing);
    });

    testWidgets("this device's own key can not be deleted", (tester) async {
      await open(tester, 'Keys');
      await tap(tester, find.text("This device's own key"));
      expect(find.text(ssh.deviceKey!.publicLine), findsOneWidget);
      expect(find.text('Delete'), findsNothing);
    });
  });

  testWidgets('a known host is forgotten only after asking', (tester) async {
    ssh.knownHosts.add((
      address: (host: '10.20.0.4', port: 2222),
      fingerprint: 'SHA256:known',
    ));
    await open(tester, 'Settings');
    await tap(tester, find.text('Show trusted servers'));
    expect(find.text('SHA256:known'), findsOneWidget);
    await tap(tester, find.byTooltip('Forget 10.20.0.4:2222?'));
    await tap(tester, find.text('Cancel'));
    expect(ssh.knownHosts, hasLength(1));
    await tap(tester, find.byTooltip('Forget 10.20.0.4:2222?'));
    await tap(tester, find.text('Forget'));
    expect(ssh.knownHosts, isEmpty);
  });

  group('import', () {
    SshFound found(String name, String host, {String? jump, String? key}) => (
      host: SshHost(
        id: name,
        name: name,
        addresses: [(host: host, port: 22)],
        settings: SshSettings(user: 'me', jumps: jump == null ? null : [jump]),
      ),
      keyFiles: [?key],
    );

    Future<void> openImport(WidgetTester tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      await open(tester, 'Servers');
      await tap(tester, find.text('Import from SSH'));
      debugDefaultTargetPlatformOverride = null;
    }

    testWidgets('shows what it found, brings jumps, and asks about keys', (
      tester,
    ) async {
      ssh.config = (
        path: '/home/me/.ssh/config',
        hosts: [
          found('web-1', 'web-1.example.com'),
          found('bastion', '203.0.113.7', key: '/home/me/.ssh/id_rsa'),
          found('inner', '10.0.0.9', jump: 'bastion'),
        ],
        leftOut: [
          (
            file: '/home/me/.ssh/config',
            line: 12,
            text: 'Match exec "true"',
            why: SshLeftOut.match,
          ),
        ],
      );
      await openImport(tester);
      expect(ssh.imported, isEmpty);
      expect(find.textContaining('already saved'), findsOneWidget);
      expect(find.textContaining('config:12  Match exec'), findsOneWidget);
      expect(find.textContaining('/home/me/.ssh/id_rsa'), findsOneWidget);

      await tap(tester, find.text('bastion'));
      expect(find.textContaining('needed by another'), findsOneWidget);
      expect(find.text('Import 2 servers'), findsOneWidget);
      ssh.notCopied = [
        (
          file: '/home/me/.ssh/id_rsa',
          error: 'This private key needs its passphrase',
        ),
      ];
      await tap(tester, find.text('Also copy 1 private key'));
      await tap(tester, find.text('Import 2 servers'));
      expect(ssh.imported, ['bastion', 'inner']);
      expect(ssh.importedKeys, isTrue);
      expect(find.textContaining('were not copied'), findsOneWidget);
    });

    testWidgets('leaves private keys alone unless told', (tester) async {
      ssh.config = (
        path: '/c',
        hosts: [found('a', 'a.example.com', key: '/k')],
        leftOut: [],
      );
      await openImport(tester);
      await tap(tester, find.text('Import 1 server'));
      expect(ssh.importedKeys, isFalse);
      expect(find.text('New server'), findsOneWidget);
    });

    testWidgets('says when there is no file, and takes another', (
      tester,
    ) async {
      await openImport(tester);
      expect(find.textContaining('not there'), findsOneWidget);
      expect(find.text('Choose a file'), findsOneWidget);
    });
  });
}
