import 'dart:io';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show AnyhowException;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/ssh/files.dart';
import 'package:zero_link/ssh/files_page.dart';
import 'package:zero_link/ssh/ssh.dart';
import 'package:zero_link/ssh/transfers.dart';

import 'fakes.dart';

void main() {
  useFakes();
  late FakeSsh ssh;
  setUp(() => ssh = FakeSsh());

  test('sizes', () {
    expect(formatSize(0), '0 B');
    expect(formatSize(999), '999 B');
    expect(formatSize(1234), '1.2 kB');
    expect(formatSize(999999), '1.0 MB');
    expect(formatSize(734003200), '734 MB');
  });

  test('server paths keep bytes that are not UTF-8', () {
    final files = FakeFiles(ssh.hosts.first);
    expect(files.parent('/'), isNull);
    expect(files.parent('/home'), '/');
    expect(files.parent('/home/me/'), '/home');
    expect(files.join('/', 'a'), '/a');
    expect(files.show(files.join('/x', 'ไฟล์')), '/x/ไฟล์');
    expect(files.join('/caf\xe9', 'a'), '/caf\xe9/a');
    expect(files.show('/caf\xe9'), '/caf\u{FFFD}');
  });

  group('this device', () {
    const local = LocalFiles();
    late Directory folder;
    setUp(() => folder = Directory.systemTemp.createTempSync('zl_files'));
    tearDown(() => folder.deleteSync(recursive: true));

    test('lists, creates, renames and removes', () async {
      final at = folder.path;
      File(local.join(at, 'a.txt')).writeAsStringSync('hello');
      await local.createFolder(local.join(at, 'sub'));
      File(local.join(local.join(at, 'sub'), 'b')).createSync();
      final listed = {for (final e in await local.list(at)) e.name: e};
      expect(listed['a.txt']!.size, 5);
      expect(listed['sub']!.kind, FileKind.folder);
      await local.remove(listed['sub']!);
      await local.rename(listed['a.txt']!.path, local.join(at, 'c.txt'));
      expect([for (final e in await local.list(at)) e.name], ['c.txt']);
    });

    test('a rename never replaces another file', () async {
      final a = File(local.join(folder.path, 'a'))..writeAsStringSync('a');
      final b = File(local.join(folder.path, 'b'))..writeAsStringSync('b');
      final failure = await local
          .rename(a.path, b.path)
          .then((_) => '', onError: (Object e) => fileFailure(e));
      expect(failure, startsWith(alreadyExists));
      expect(b.readAsStringSync(), 'b');
    });

    test('removing a link leaves what it leads to', () async {
      final kept = Directory(local.join(folder.path, 'kept'))..createSync();
      File(local.join(kept.path, 'x')).createSync();
      final link = Link(local.join(folder.path, 'link'))..createSync(kept.path);
      final entry = (await local.list(folder.path))
          .firstWhere((e) => e.path == link.path);
      expect(entry.kind, FileKind.link);
      await local.remove(entry);
      expect(kept.listSync(), hasLength(1));
    }, skip: Platform.isWindows);
  });

  group('transfers', () {
    late FilesDesk desk;
    late FakeFiles server;
    Future<void> settled() => Future<void>.delayed(Duration.zero);

    setUp(() async {
      desk = FilesDesk(ssh, local: FakeFiles(ssh.hosts.first))
        ..connect(ssh.hosts.first);
      await desk.here.open();
      await settled();
      server = ssh.files.single;
    });

    test('three at a time, in order', () async {
      desk.upload([for (var i = 0; i < 5; i++) ('/$i', '$i')]);
      await settled();
      expect(server.copies.where((c) => c.runs.isNotEmpty), hasLength(3));
      await server.copies[1].now.close();
      await settled();
      expect(server.copies[3].runs, [false]);
      expect(server.copies[4].runs, isEmpty);
    });

    test('pausing stops, resuming waits until it has stopped', () async {
      desk.upload([('/a', 'a')]);
      await settled();
      final copy = desk.transfers.single;
      server.copies.single.now.add((done: 5, total: 10, skipped: const []));
      await settled();
      desk.pause(copy);
      desk.resume(copy);
      await settled();
      expect(server.copies.single.runs, [false, false]);
      expect(copy.state, CopyState.running);
      expect(copy.done, 5);
    });

    test('what is there is replaced only when told', () async {
      desk.download(desk.there!.shown.take(1), '/tmp');
      await settled();
      final copy = desk.transfers.single;
      server.copies.single.now.addError(AnyhowException('$alreadyExists\nx'));
      await settled();
      expect(copy.state, CopyState.exists);
      desk.resume(copy, overwrite: true);
      await settled();
      expect(server.copies.single.runs, [false, true]);
    });

    test('cancelling removes the parts, or says that it could not', () async {
      desk.upload([('/a', 'a'), ('/b', 'b')]);
      await settled();
      final [a, b] = List.of(desk.transfers);
      await desk.cancel(a);
      expect(server.copies[0].discarded, isTrue);
      expect(desk.transfers, [b]);
      server.copies[1].failDiscard = true;
      await desk.cancel(b);
      expect(b.leftover, isTrue);
      expect(desk.transfers, [b]);
      await desk.cancel(b);
      expect(desk.transfers, isEmpty);
    });

    test('one that goes on after all has nothing left over', () async {
      desk.upload([('/a', 'a')]);
      await settled();
      server.copies.single.failDiscard = true;
      final copy = desk.transfers.single;
      await desk.cancel(copy);
      expect(copy.leftover, isTrue);
      desk.resume(copy);
      await settled();
      await server.copies.single.now.close();
      await settled();
      expect((copy.state, copy.leftover), (CopyState.done, false));
    });

    test('a server left behind stays until its copies are done', () async {
      desk.upload([('/a', 'a')]);
      await settled();
      desk.connect(ssh.hosts[1]);
      expect(ssh.closed, isEmpty);
      await server.copies.single.now.close();
      await settled();
      expect(ssh.closed, [server]);
    });

    test('trying again after the end reconnects first', () async {
      desk.upload([('/a', 'a')]);
      await settled();
      server.copies.single.now.addError(
        AnyhowException('The SSH connection was closed'),
      );
      await settled();
      server.state = const SshEnded(error: 'The SSH connection was closed');
      desk.resume(desk.transfers.single);
      expect(server.said, ['retry']);
    });

    test('a folder that does not open keeps the one before', () async {
      final view = desk.there!;
      await view.open('/root');
      expect(view.folder, '/home/me');
      expect(view.error, isNotNull);
      expect(view.shown, hasLength(3));
      view.toggleHidden();
      expect(view.shown, hasLength(4));
      expect(view.shown.first.name, 'www');
    });
  });

  group('page', () {
    Future<FakeFiles> openFiles(WidgetTester tester, Size size) async {
      await pumpApp(tester, size, ssh: ssh);
      await tester.tap(find.text('Files').first);
      await tester.pump(const Duration(seconds: 1));
      final card = find.text('web-1').last;
      await tester.ensureVisible(card);
      await tester.tap(card);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      return ssh.files.single;
    }

    testWidgets('a phone browses, goes back, and downloads', (tester) async {
      final server = await openFiles(tester, phone);
      await tester.tap(find.text('www'));
      await tester.pumpAndSettle();
      expect(find.text('index.html'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('notes.txt'), findsOneWidget);
      expect(find.text('Show 1 hidden file'), findsOneWidget);

      await tester.tap(find.text('notes.txt'));
      await tester.pump();
      expect(find.text('1 selected'), findsOneWidget);
      // The folder of this device is read from the disk.
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('Download'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();
      expect(server.copies.single.what, startsWith('/home/me/notes.txt > '));
      server.copies.single.now.add((done: 617, total: 1234, skipped: const []));
      await tester.pump();
      await tester.tap(find.text('1 transfer left'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('617 B of 1.2 kB'), findsOneWidget);
      server.copies.single.now
        ..add((done: 1234, total: 1234, skipped: const ['dev/null']))
        ..close();
      await tester.pumpAndSettle();
      expect(find.text('Done, but 1 item was left out'), findsOneWidget);
      await tester.tap(find.text('Show'));
      await tester.pumpAndSettle();
      expect(find.text('dev/null'), findsOneWidget);
    });

    testWidgets('deleting asks first', (tester) async {
      await openFiles(tester, phone);
      await tester.tap(find.text('notes.txt'));
      await tester.pump();
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('notes.txt'), findsNothing);
      expect(find.text('backup.tar'), findsOneWidget);
    });

    testWidgets('a name can not lead out of its folder', (tester) async {
      final server = await openFiles(tester, phone);
      await tester.tap(find.byTooltip('New folder'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '../x');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Type a name without /'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'รูป');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('รูป'), findsOneWidget);
      expect(server.folders, hasLength(3));
    });
  });
}
