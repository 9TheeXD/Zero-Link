import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/android.dart';
import 'package:zero_link/app_state.dart';
import 'package:zero_link/checks.dart';
import 'package:zero_link/checks_page.dart';
import 'package:zero_link/src/rust/api/checks.dart';

import 'fakes.dart';
import 'shell_test.dart' show FakeDriver;

Future<void> _open(WidgetTester tester, String settings, String check) async {
  await tester.tap(find.text(settings));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text(check));
  await tester.tap(find.text(check));
  await tester.pumpAndSettle();
  expect(find.byType(ChecksPage), findsOneWidget);
}

void main() {
  useFakes();

  testWidgets('a PC says what is missing, and gets it', (tester) async {
    final firewall = FakeFirewall()..userAgrees = false;
    final driver = FakeDriver()..agrees = true;
    await pumpApp(tester, desktop, firewall: firewall, extraDisplay: driver);
    await _open(tester, 'Settings', 'Check now');
    expect(find.text('Not ready'), findsNWidgets(3));

    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(find.text('Not ready'), findsNWidgets(3), reason: 'not agreed');
    firewall.userAgrees = true;
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Install'));
    await tester.pumpAndSettle();
    // With the video extension, the controller driver, the camera and VB-CABLE, which were there.
    expect(find.text('Ready'), findsNWidgets(6));
    // Nobody controls this PC yet.
    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();
    expect(find.textContaining('First allow a linked device'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(ChecksPage), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('a PC without HEVC says where it comes from', (tester) async {
    rust.hevcExtension = false;
    await pumpApp(tester, desktop);
    await _open(tester, 'Settings', 'Check now');
    expect(find.textContaining('Needs: HEVC Video Extensions'), findsOneWidget);
    expect(find.text('Open official page'), findsOneWidget);
    rust.hevcExtension = true;
    hideAndShow(tester);
    await tester.pumpAndSettle();
    expect(find.text('Open official page'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('a PC without the driver for controllers names it', (
    tester,
  ) async {
    rust.controllerDriver = false;
    await pumpApp(tester, desktop);
    await _open(tester, 'Settings', 'Check now');
    expect(find.textContaining('Needs: ViGEmBus'), findsOneWidget);
    expect(find.text('Open official page'), findsOneWidget);
    expect(find.text('Install'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('a Linux desktop says what it has', (tester) async {
    rust.linux.addAll([
      LinuxNeed.codecs,
      LinuxNeed.input,
      LinuxNeed.volumes,
      LinuxNeed.bluetooth,
      LinuxNeed.open,
    ]);
    await pumpApp(tester, desktop);
    await _open(tester, 'Settings', 'Check now');
    expect(find.text('Ready'), findsNWidgets(7));
    expect(find.text('Not ready'), findsNWidgets(2));
    // What the owner installs: its name, and the official page.
    expect(find.textContaining('Needs: gnome-keyring'), findsOneWidget);
    final opened = <Object?>[];
    var works = true;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (call) async {
        opened.add((call.arguments as Map)['url']);
        return works;
      },
    );
    final button = find.text('Open official page').last;
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(opened, ['https://gitlab.gnome.org/GNOME/gnome-keyring']);
    works = false;
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.textContaining('That did not work'), findsOneWidget);
    // It is gone, or there, when the owner comes back.
    rust.linux.addAll(LinuxNeed.values);
    hideAndShow(tester);
    await tester.pumpAndSettle();
    // Without Wayland the screen cannot be shared, whatever is installed.
    final wayland = Platform.environment['WAYLAND_DISPLAY'] != null;
    expect(find.text('Ready'), findsNWidgets(wayland ? 9 : 8));
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets(
    'a phone opens the right page of its system',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final android = defaultTargetPlatform == TargetPlatform.android;
      var allowed = false;
      var asked = 0;
      final fixed = <Object?>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('zero_link/checks'),
        (call) async {
          if (call.method == 'has') return allowed;
          fixed.add(call.arguments);
          return null;
        },
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('zero_link/screen'),
        (call) async => allowed,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('zero_link/sharing'),
        (call) async {
          if (call.method.startsWith('can')) return allowed;
          fixed.add(call.method);
          return null;
        },
      );
      controllable = readsNotices = android;
      addTearDown(() => controllable = readsNotices = false);
      rust.paired = [peer(fpA, 'desk')];
      final state = await pumpApp(tester, const Size(360, 740));
      state.setLanguage('th');
      await tester.pumpAndSettle();
      await _open(tester, 'การตั้งค่า', 'เริ่มตรวจ');
      final open = find.text('เปิดการตั้งค่า');
      for (var i = 0; i < open.evaluate().length; i++) {
        await tester.ensureVisible(open.at(i));
        await tester.tap(open.at(i));
        await tester.pumpAndSettle();
        // Before some of them its owner has to agree to what is read.
        final agree = find.text('ยอมรับและเปิดการตั้งค่า');
        if (agree.evaluate().isEmpty) continue;
        asked++;
        await tester.ensureVisible(agree);
        await tester.tap(agree);
        await tester.pumpAndSettle();
      }
      expect(asked, android ? 2 : 0);
      expect(
        fixed,
        android
            ? [
                'notifications',
                'battery',
                'openSettings',
                'openNoticeSettings',
                'sound',
                'camera',
              ]
            : ['network', 'notifications', 'camera', 'microphone'],
      );
      expect(find.text('ระบบไม่บอก'), android ? findsNothing : findsOneWidget);

      allowed = true;
      state.peers.single.status = PeerStatus.connected;
      hideAndShow(tester);
      await settle(tester);
      expect(find.text('พร้อม'), findsNWidgets(android ? 6 : 5));
      expect(open, findsNothing);
      await tester.pump(const Duration(seconds: 5));
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets('what went wrong is said', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('zero_link/checks'),
      (call) async => call.method == 'has'
          ? false
          : throw PlatformException(code: 'gone', message: 'no such page'),
    );
    await pumpApp(tester, phone);
    await _open(tester, 'Settings', 'Check now');
    await tester.tap(find.text('Open settings').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('no such page'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  test('the rule for uinput is the one of the package', () {
    final rule = File('../../packaging/linux/70-zero-link-uinput.rules');
    expect(rule.readAsStringSync().trim(), inputRule);
    expect(allowInput, contains("echo '$inputRule' >"));
    expect(partsOf('KDE'), ('xdg-desktop-portal-kde', 'kwallet'));
    expect(partsOf('ubuntu:GNOME').$1, 'xdg-desktop-portal-gnome');
    expect(partsOf('sway').$1, 'xdg-desktop-portal-wlr');
  });
}
