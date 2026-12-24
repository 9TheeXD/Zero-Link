import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/app_state.dart';
import 'package:zero_link/src/rust/api/link.dart';
import 'package:zero_link/src/rust/api/system.dart';

import 'fakes.dart';

final _media = noGrants.set(Permission.media, true);
final _system = noGrants.set(Permission.system, true);
final _both = _media.set(Permission.system, true);

const _playing = MediaState(
  players: [
    Player(
      id: 'spotify',
      name: 'Spotify',
      title: 'ก่อนฤดูฝน',
      artist: 'The TOYS',
      playing: true,
      position: 61000,
      length: 243000,
      canSeek: true,
      canNext: true,
      canPrevious: false,
    ),
  ],
  main: Volume(id: '', name: '', percent: 50, muted: false),
  programs: [
    Volume(id: 'chrome', name: 'chrome', percent: 80, muted: true),
    Volume(id: 'system sounds', name: '', percent: 100, muted: false),
  ],
);

const _busy = SystemState(
  cpu: 37,
  memoryUsed: 8000000000,
  memoryTotal: 16000000000,
  netDown: 1500000,
  netUp: 20000,
  cpuHeat: 61,
  can: [PowerAction.lock, PowerAction.shutDown],
);

const _button = 'Control without the screen';

Future<void> _open(
  WidgetTester tester,
  Size size, {
  required Grants allowed,
  String button = _button,
}) async {
  rust.paired = [peer(fpA, 'desk', connected: true, allowed: allowed)];
  await pumpApp(tester, size);
  await tester.ensureVisible(find.text('desk').first);
  await tester.tap(find.text('desk').first);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text(button));
  await tester.tap(find.text(button));
  // The bars that wait for the computer never settle.
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  useFakes();

  testWidgets('media and volumes', (tester) async {
    await _open(tester, phone, allowed: _media);
    rust.media.add(_playing);
    await settle(tester);
    expect(find.text('ก่อนฤดูฝน'), findsOneWidget);
    expect(find.text('The TOYS · Spotify'), findsOneWidget);
    expect(find.text('01:01 / 04:03'), findsOneWidget);
    expect(find.text('System sounds'), findsOneWidget);
    // Only what is allowed.
    expect(find.text('Power'), findsNothing);
    expect(rust.media.hasListener, isTrue);

    rust.calls.clear();
    await tester.tap(find.byTooltip('Pause'));
    await tester.tap(find.byTooltip('Previous'), warnIfMissed: false);
    await tester.tap(find.byTooltip('Unmute chrome'));
    await settle(tester);
    expect(rust.calls, [
      'press a spotify PlayerKey.playPause()',
      'volume a chrome VolumeChange.mute(muted: false)',
    ]);

    // The slider stays where it was put, and the computer hears where that is.
    rust.calls.clear();
    final slider = find.byType(Slider).at(1);
    await tester.drag(slider, const Offset(400, 0));
    await settle(tester);
    expect(rust.calls.last, 'volume a  VolumeChange.to(percent: 100)');
    expect(tester.widget<Slider>(slider).value, 100);
    rust.media.add(_playing);
    await settle(tester);
    expect(tester.widget<Slider>(slider).value, 50);

    rust.pairError = 'The player did not do it';
    await tester.tap(find.byTooltip('Next'));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('The player did not do it'), findsOneWidget);
  });

  testWidgets('load says what is not known, and off asks first', (
    tester,
  ) async {
    await _open(tester, desktop, allowed: _system);
    rust.system.add(_busy);
    await settle(tester);
    expect(find.text('37%'), findsOneWidget);
    expect(find.text('8.0 GB / 16.0 GB'), findsOneWidget);
    expect(find.text('Processor 61 °C'), findsOneWidget);
    // The graphics card and the disk.
    expect(find.text("Its system doesn't tell"), findsNWidgets(2));
    expect(find.text('Sleep'), findsNothing);

    rust.calls.clear();
    await tester.ensureVisible(find.text('Lock'));
    await tester.tap(find.text('Lock'));
    await settle(tester);
    expect(rust.calls, ['power a lock']);

    rust.calls.clear();
    // As with a keyboard, so Enter has a button to press.
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    await tester.tap(find.text('Shut down'));
    await tester.pumpAndSettle();
    expect(find.text('Shut down desk?'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Shut down desk?'), findsNothing);
    expect(rust.calls, isEmpty);

    await tester.tap(find.text('Shut down'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shut down').last);
    await tester.pumpAndSettle();
    expect(rust.calls, ['power a shutDown']);
  });

  testWidgets('asks the computer only while the page is there', (tester) async {
    await _open(tester, phone, allowed: _both);
    final media = rust.media, system = rust.system;
    media.add(_playing);
    system.add(_busy);
    await settle(tester);
    hideAndShow(
      tester,
      whileHidden: () {
        expect(media.hasListener, isFalse);
        expect(system.hasListener, isFalse);
      },
    );
    await settle(tester);
    expect(rust.media, isNot(media));
    expect(rust.media.hasListener, isTrue);

    // Its owner takes one back.
    rust.events.add(
      LinkEvent.changed(
        peer: peer(fpA, 'desk', connected: true, allowed: _media),
      ),
    );
    await settle(tester);
    expect(rust.system.hasListener, isFalse);
    expect(find.text('Power'), findsNothing);

    // It ends by itself, and is opened again.
    final before = rust.media;
    await before.close();
    await tester.pump(const Duration(seconds: 3));
    expect(rust.media, isNot(before));

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(rust.media.hasListener, isFalse);
    // The app looks after its links once it is back.
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('wakes a computer that is off', (tester) async {
    rust.paired = [peer(fpA, 'desk', wakes: true), peer(fpB, 'old')];
    await pumpApp(tester, desktop);
    await tester.tap(find.text('old'));
    await tester.pumpAndSettle();
    expect(find.text('Wake it up'), findsNothing);
    await tester.ensureVisible(find.text('desk'));
    await tester.tap(find.text('desk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wake it up'));
    await tester.pump();
    expect(rust.calls.last, 'wake a');
    expect(find.textContaining('can take a minute'), findsOneWidget);
  });

  testWidgets('iOS may not send what wakes', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    rust.paired = [peer(fpA, 'desk', wakes: true)];
    await pumpApp(tester, phone);
    await tester.ensureVisible(find.text('desk'));
    await tester.tap(find.text('desk'));
    await tester.pumpAndSettle();
    expect(find.text('Connect'), findsOneWidget);
    expect(find.text('Wake it up'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('fits a 360px phone in Thai with doubled text', (tester) async {
    tester.platformDispatcher.localesTestValue = [const Locale('th')];
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await _open(
      tester,
      const Size(360, 640),
      allowed: _both,
      button: 'คุมเครื่องโดยไม่เปิดจอ',
    );
    rust.media.add(_playing);
    rust.system.add(_busy);
    await settle(tester);
    await tester.ensureVisible(find.text('ปิดเครื่อง'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
