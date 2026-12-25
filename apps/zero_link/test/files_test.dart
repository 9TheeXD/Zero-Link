import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show AnyhowException;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/l10n/l10n.dart';
import 'package:zero_link/ssh/file_pane.dart';
import 'package:zero_link/ssh/file_preview.dart';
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
    final local = LocalFiles();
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

    test(
      'a phone has nothing above the folders that it lets one see',
      () async {
        final own = folder.path;
        final phone = LocalFiles({own: 'Zero Link', '/cloud/x': 'Work'});
        expect(await phone.home(), own);
        expect(phone.parent(own), isNull);
        expect(phone.parent('$own/a'), own);
        expect(crumbs(phone, '$own/a'), [(own, 'Zero Link'), ('$own/a', 'a')]);
        expect(crumbs(phone, '/cloud/x'), [('/cloud/x', 'Work')]);
        // Not the one of another folder that begins with the same letters.
        expect(phone.show('/cloud/xy'), '/cloud/xy');
        // As iOS names one that is only in iCloud.
        File('$own/.a.pdf.icloud').createSync();
        final away = (await phone.list(own)).single;
        expect((away.name, away.path), ('a.pdf', '$own/a.pdf'));
        expect((await local.list(own)).single.name, '.a.pdf.icloud');
      },
      skip: Platform.isWindows,
    );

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

  group('a folder', () {
    late FileView view;
    setUp(() async {
      fileLook.change(grid: false, size: 1, sort: FileSort.name, down: false);
      view = FileView(FakeFiles(ssh.hosts.first));
      await view.open();
    });
    List<String> names() => [for (final e in view.shown) e.name];
    Set<String> chosen() => {for (final e in view.chosen) e.name};

    test('is sorted, with folders first either way', () {
      expect(names(), ['www', 'backup.tar', 'notes.txt']);
      fileLook.sortBy(FileSort.name);
      expect(names(), ['www', 'notes.txt', 'backup.tar']);
      fileLook.sortBy(FileSort.size);
      expect(names(), ['www', 'backup.tar', 'notes.txt']);
      fileLook.sortBy(FileSort.type);
      expect(names(), ['www', 'notes.txt', 'backup.tar']);
    });

    test('keeps how it is shown on the device', () async {
      await fileLook.load();
      fileLook.change(grid: true, size: 3, sort: FileSort.modified, down: true);
      final next = FileLook();
      await next.load();
      expect(
        (next.grid, next.size, next.sort, next.down),
        (true, 3, FileSort.modified, true),
      );
      File('${dataDir.path}/files.json').writeAsStringSync('{"size": 99, "g');
      await next.load();
      expect((next.grid, next.size), (false, 1));
    });

    test('ranges grow and shrink from where they began', () {
      view.step(1);
      expect(chosen(), {'www'});
      view.step(5, extend: true);
      expect(chosen(), {'www', 'backup.tar', 'notes.txt'});
      view.step(-1, extend: true);
      expect(chosen(), {'www', 'backup.tar'});
      view.point('/home/me/www', toggle: true);
      expect(chosen(), {'backup.tar'});
    });

    test('a folder never goes into itself', () {
      final www = view.shown.first;
      expect(view.canMove([www], '/home/me/www'), isFalse);
      expect(view.canMove([www], '/home/me/www/sub'), isFalse);
      expect(view.canMove([www], '/home/me'), isFalse);
      expect(view.canMove([www], '/home/me/www2'), isTrue);
      expect(view.canMove([www], '/'), isTrue);
    });

    test('moving keeps a name that is not UTF-8', () {
      const entry = FileEntry(
        path: '/home/me/caf\xe9',
        name: 'caf\u{FFFD}',
        kind: FileKind.file,
      );
      expect(view.side.moved(entry, '/x'), '/x/caf\xe9');
    });

    test('the way to it', () {
      expect(crumbs(view.side, '/home/me'), [
        ('/', '/'),
        ('/home', 'home'),
        ('/home/me', 'me'),
      ]);
    });
  });

  test('a move stops at a name that is taken, and loses nothing', () async {
    final folder = Directory.systemTemp.createTempSync('zl_move');
    addTearDown(() => folder.deleteSync(recursive: true));
    final local = LocalFiles();
    final sub = Directory(local.join(folder.path, 'sub'))..createSync();
    File(local.join(folder.path, 'a')).writeAsStringSync('new');
    File(local.join(folder.path, 'b')).writeAsStringSync('b');
    File(local.join(sub.path, 'b')).writeAsStringSync('old');
    final view = FileView(local);
    await view.open(folder.path);
    await view.move([
      for (final e in view.shown)
        if (e.kind == FileKind.file) e,
    ], sub.path);
    expect(fileFailure(view.error!), startsWith(alreadyExists));
    expect(File(local.join(sub.path, 'a')).readAsStringSync(), 'new');
    expect(File(local.join(sub.path, 'b')).readAsStringSync(), 'old');
    expect([for (final e in view.shown) e.name], ['sub', 'b']);
  });

  test('a move to another drive says so and loses nothing', () async {
    final from = Directory.systemTemp.createTempSync('zl_move');
    final to = Directory('/dev/shm').createTempSync('zl_move');
    addTearDown(() {
      from.deleteSync(recursive: true);
      to.deleteSync(recursive: true);
    });
    final file = File('${from.path}/a')..writeAsStringSync('a');
    final sub = Directory('${from.path}/sub')..createSync();
    for (final path in [file.path, sub.path]) {
      final failure = await LocalFiles()
          .rename(path, '${to.path}/x')
          .then((_) => '', onError: (Object e) => fileFailure(e));
      expect(failure, startsWith(otherDrive));
    }
    expect(file.readAsStringSync(), 'a');
    expect(sub.existsSync(), isTrue);
    expect(to.listSync(), isEmpty);
  }, skip: !Platform.isLinux);

  testWidgets('an iPad shows its own folder, and those its owner opens', (
    tester,
  ) async {
    late Directory own, work;
    await tester.runAsync(() async {
      own = Directory.systemTemp.createTempSync('zl_own');
      work = Directory.systemTemp.createTempSync('zl_work');
      File('${work.path}/plan.txt').createSync();
    });
    addTearDown(() {
      own.deleteSync(recursive: true);
      work.deleteSync(recursive: true);
    });
    final opened = <List<String>>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    const channel = MethodChannel('zero_link/folders');
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'list':
          return opened;
        case 'add':
          opened.add([work.path, 'Work']);
          return work.path;
        case 'remove':
          opened.removeWhere((folder) => folder.first == call.arguments);
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    tester.view.physicalSize = desktop;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final desk = FilesDesk(ssh, local: LocalFiles({own.path: 'Zero Link'}));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: FilesPage(
            desk: desk,
            places: const [],
            onSearch: () async => null,
          ),
        ),
      ),
    );
    // The files are real ones.
    Future<void> settled() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> choose(String item) async {
      await tester.tap(find.byTooltip('Other folders'));
      await settled();
      await tester.tap(find.text(item).last, warnIfMissed: false);
      await settled();
    }

    await settled();
    expect(find.text('Zero Link'), findsOneWidget);
    expect(find.textContaining('the Files app shows them'), findsOneWidget);
    expect(find.byTooltip('Go to a folder'), findsNothing);
    final up = find.widgetWithIcon(IconButton, Icons.arrow_upward);
    expect(tester.widget<IconButton>(up).onPressed, isNull);

    await choose('Open another folder…');
    expect(find.text('plan.txt'), findsOneWidget);
    expect(find.text('Work'), findsOneWidget);
    expect(tester.widget<IconButton>(up).onPressed, isNull);
    await choose('Zero Link');
    expect(desk.here.folder, own.path);
    await choose('Work');
    await choose('Take “Work” off this list');
    expect(desk.here.folder, own.path);
    expect(File('${work.path}/plan.txt').existsSync(), isTrue);
    expect((desk.here.side as LocalFiles).roots.keys, [own.path]);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  group('two panes', () {
    late FilesDesk desk;
    late FakeFiles here;
    const mouse = PointerDeviceKind.mouse;
    Finder inPane(int pane, String name) => find.descendant(
      of: find.byType(FilePane).at(pane),
      matching: find.text(name),
    );

    Future<FakeFiles> pumpPanes(
      WidgetTester tester, {
      bool grid = false,
    }) async {
      fileLook.change(grid: grid, size: 1, sort: FileSort.name, down: false);
      tester.view.physicalSize = desktop;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      here = FakeFiles(ssh.hosts.first);
      desk = FilesDesk(ssh, local: here)..connect(ssh.hosts.first);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: FilesPage(
              desk: desk,
              places: const [],
              onSearch: () async => null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Reading the look of the disk of the test came between.
      fileLook.change(grid: grid);
      await tester.pumpAndSettle();
      return ssh.files.single;
    }

    Future<void> hold(
      WidgetTester tester,
      LogicalKeyboardKey key,
      Future<void> Function() what,
    ) async {
      await tester.sendKeyDownEvent(key);
      await what();
      await tester.sendKeyUpEvent(key);
      await tester.pumpAndSettle();
    }

    Future<void> drag(
      WidgetTester tester,
      Finder from,
      Finder to, {
      PointerDeviceKind kind = mouse,
    }) async {
      final press = await tester.startGesture(
        tester.getCenter(from),
        kind: kind,
      );
      if (kind != mouse) await tester.pump(const Duration(seconds: 1));
      await press.moveBy(const Offset(12, 0));
      await press.moveTo(tester.getCenter(to));
      await tester.pump();
      await press.up();
      await tester.pumpAndSettle();
    }

    for (final grid in [false, true]) {
      testWidgets('all that is selected is dragged, grid: $grid', (
        tester,
      ) async {
        final server = await pumpPanes(tester, grid: grid);
        await tester.tap(inPane(0, 'notes.txt'), kind: mouse);
        await hold(
          tester,
          LogicalKeyboardKey.controlLeft,
          () => tester.tap(inPane(0, 'backup.tar'), kind: mouse),
        );
        expect(desk.here.selected, hasLength(2));
        await drag(tester, inPane(0, 'backup.tar'), inPane(1, 'www'));
        expect(
          [for (final copy in server.copies) copy.what],
          [
            '/home/me/backup.tar > /home/me/www',
            '/home/me/notes.txt > /home/me/www',
          ],
        );
        expect(here.said, isEmpty);
      });
    }

    testWidgets('a drag to the other pane copies, within one it moves', (
      tester,
    ) async {
      final server = await pumpPanes(tester);
      await drag(tester, inPane(1, 'notes.txt'), inPane(0, 'backup.tar'));
      expect(server.copies.single.what, '/home/me/notes.txt > /home/me');
      await drag(tester, inPane(1, 'notes.txt'), inPane(1, 'www'));
      expect(server.said, ['/home/me/notes.txt > /home/me/www/notes.txt']);
      // Up, by the path above the list.
      await drag(tester, inPane(1, 'backup.tar'), inPane(1, 'home'));
      expect(server.said.last, '/home/me/backup.tar > /home/backup.tar');
      // Where it is already, and into itself.
      await drag(tester, inPane(1, 'notes.txt'), inPane(1, 'backup.tar'));
      await drag(tester, inPane(1, 'www'), inPane(1, 'www'));
      expect(server.said, hasLength(2));
      expect(server.copies, hasLength(1));
    });

    testWidgets('a finger holds to select, and drags after that', (
      tester,
    ) async {
      final server = await pumpPanes(tester);
      await tester.longPress(inPane(1, 'notes.txt'));
      await tester.pumpAndSettle();
      expect(desk.there!.selected, {'/home/me/notes.txt'});
      expect(server.said, isEmpty);
      await drag(
        tester,
        inPane(1, 'backup.tar'),
        inPane(1, 'www'),
        kind: PointerDeviceKind.touch,
      );
      expect(server.said, [
        '/home/me/notes.txt > /home/me/www/notes.txt',
        '/home/me/backup.tar > /home/me/www/backup.tar',
      ]);
    });

    testWidgets('a drag held at the edge scrolls', (tester) async {
      final server = await pumpPanes(tester);
      server.folders['/home/me']!.addAll([
        for (var i = 10; i < 70; i++)
          FakeFiles.entry('/home/me/f$i', FileKind.folder),
      ]);
      await desk.there!.open();
      await tester.pumpAndSettle();
      final press = await tester.startGesture(
        tester.getCenter(inPane(1, 'f10')),
        kind: mouse,
      );
      await press.moveBy(const Offset(12, 0));
      await press.moveTo(Offset(tester.getCenter(inPane(1, 'f10')).dx, 850));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(inPane(1, 'f10'), findsNothing);
      await press.moveTo(tester.getCenter(find.byType(FilePane).first));
      await tester.pump();
      await press.up();
      await tester.pumpAndSettle();
      expect(server.copies.single.what, '/home/me/f10 > /home/me');
    });

    testWidgets('the keys of a file manager', (tester) async {
      final server = await pumpPanes(tester);
      final view = desk.there!;
      Future<void> key(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }

      await tester.tap(inPane(1, 'www'), kind: mouse);
      await tester.pumpAndSettle();
      expect(view.selected, {'/home/me/www'});
      await key(LogicalKeyboardKey.enter);
      expect(view.folder, '/home/me/www');
      await key(LogicalKeyboardKey.backspace);
      expect(view.folder, '/home/me');
      expect(view.cursor, '/home/me/www');
      await key(LogicalKeyboardKey.arrowDown);
      expect(view.selected, {'/home/me/backup.tar'});
      await hold(
        tester,
        LogicalKeyboardKey.shiftLeft,
        () => key(LogicalKeyboardKey.arrowDown),
      );
      expect(view.selected, hasLength(2));
      await key(LogicalKeyboardKey.escape);
      expect(view.selected, isEmpty);
      await hold(
        tester,
        LogicalKeyboardKey.controlLeft,
        () => key(LogicalKeyboardKey.keyA),
      );
      expect(view.selected, hasLength(3));

      // Cut here, pasted a folder further down.
      await tester.tap(inPane(1, 'notes.txt'), kind: mouse);
      await tester.pumpAndSettle();
      await hold(
        tester,
        LogicalKeyboardKey.controlLeft,
        () => key(LogicalKeyboardKey.keyX),
      );
      await key(LogicalKeyboardKey.home);
      await key(LogicalKeyboardKey.enter);
      await hold(
        tester,
        LogicalKeyboardKey.controlLeft,
        () => key(LogicalKeyboardKey.keyV),
      );
      expect(server.said, ['/home/me/notes.txt > /home/me/www/notes.txt']);
      expect(desk.clip, isNull);

      await hold(
        tester,
        LogicalKeyboardKey.altLeft,
        () => key(LogicalKeyboardKey.arrowUp),
      );
      await key(LogicalKeyboardKey.end);
      await key(LogicalKeyboardKey.f2);
      await tester.enterText(find.byType(TextField), 'todo.txt');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(server.said.last, '/home/me/notes.txt > /home/me/todo.txt');
      await key(LogicalKeyboardKey.delete);
      expect(find.text('Delete notes.txt?'), findsOneWidget);
      await key(LogicalKeyboardKey.escape);
      expect(find.text('Delete notes.txt?'), findsNothing);
      expect(inPane(1, 'notes.txt'), findsOneWidget);
    });

    testWidgets('a right click selects and offers what can be done', (
      tester,
    ) async {
      await pumpPanes(tester);
      await tester.tap(
        inPane(0, 'notes.txt'),
        kind: mouse,
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      expect(desk.here.selected, {'/home/me/notes.txt'});
      await tester.tap(find.text('Move'));
      await tester.pumpAndSettle();
      expect(desk.clip!.cut, isTrue);
      expect(find.text('Paste'), findsOneWidget);
    });

    /// Real files need real time.
    Future<void> land(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    Iterable<Directory> fetched() => dataDir
        .listSync()
        .whereType<Directory>()
        .where((d) => d.path.contains('zero_link_preview'));

    testWidgets('a file of a server is fetched to be read, then removed', (
      tester,
    ) async {
      final server = await pumpPanes(tester);
      await tester.tap(inPane(1, 'notes.txt'), kind: mouse);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await land(tester);
      final into = server.copies.single.what.split(' > ').last;
      expect(into, startsWith(dataDir.path));
      File('$into/any name').writeAsStringSync('<b>hello</b>\nworld');
      server.copies.single.now.close();
      await land(tester);
      expect(find.text('<b>hello</b>'), findsOneWidget);
      expect(find.text('2 / 2'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await land(tester);
      expect(find.byType(FilePreview), findsNothing);
      expect(fetched(), isEmpty);
    });

    testWidgets('closing or a file larger than listed stops the fetching', (
      tester,
    ) async {
      final server = await pumpPanes(tester);
      await tester.tap(inPane(1, 'notes.txt'), kind: mouse);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await land(tester);
      server.copies[0].now.add((done: 1, total: 6000000, skipped: const []));
      await land(tester);
      expect(server.copies[0].stopped, isTrue);
      expect(
        find.text('This file is too large for a preview.'),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await land(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await land(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await land(tester);
      expect(server.copies[1].stopped, isTrue);
      expect(fetched(), isEmpty);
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
