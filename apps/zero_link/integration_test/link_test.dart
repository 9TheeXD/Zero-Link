import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:zero_link/app_state.dart';
import 'package:zero_link/main.dart';
import 'package:zl_video/zl_video.dart';

/// Run on an emulator or simulator against `the_pc_of_the_phone_test` in rust/src/screen/tests.rs on
/// the machine around it.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('pairs with a real host, sees its screen and clicks on it', (
    tester,
  ) async {
    Future<void> until(String what, bool Function() done) async {
      for (var i = 0; !done(); i++) {
        expect(i, lessThan(300), reason: 'waited in vain for $what');
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    final state = AppState(isMobile: true);
    await state.start();
    expect(state.startError, isNull);
    state.setLanguage('en');
    final boundary = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: ZeroLinkApp(state: state),
      ),
    );

    // Through a shell and adb, `&` does not survive, so CI passes the link in hex.
    const hex = String.fromEnvironment('PAIRING_URI_HEX');
    final uri = String.fromCharCodes([
      for (var i = 0; i < hex.length; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16),
    ]);
    await state.pair(uri);
    final pc = state.peers.single;
    await until('a round trip', () => pc.rttMicros != null);
    await until('the permission', () => pc.allowed.view && pc.allowed.control);

    await until(
      'the button',
      () => find.text('View screen').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('View screen'));
    await until(
      'a picture',
      () => find.byType(VideoView).evaluate().isNotEmpty,
    );

    /// At places on the shared screen, from 0 to 1 across and down.
    Future<List<Color>> colors(List<Offset> places) async {
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await render.toImage();
      final data = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      final screen = tester.getRect(find.byType(VideoView));
      return [
        for (final place in places)
          () {
            final x = (screen.left + screen.width * place.dx).toInt();
            final y = (screen.top + screen.height * place.dy).toInt();
            final rgba = Uint8List.sublistView(
              data!,
              (y * image.width + x) * 4,
            );
            return Color.fromARGB(rgba[3], rgba[0], rgba[1], rgba[2]);
          }(),
      ];
    }

    bool near(Color color, int red, int green, int blue) =>
        (color.r * 255 - red).abs() < 40 &&
        (color.g * 255 - green).abs() < 40 &&
        (color.b * 255 - blue).abs() < 40;

    // The fourth, sixth and last of seven bars.
    const bars = [
      Offset(3.5 / 7, .3),
      Offset(5.5 / 7, .3),
      Offset(6.5 / 7, .3),
    ];
    var seen = <Color>[];
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      seen = await colors(bars);
      if (near(seen[0], 0, 255, 0)) break;
    }
    expect(near(seen[0], 0, 255, 0), isTrue, reason: '$seen');
    expect(near(seen[1], 255, 0, 0), isTrue, reason: '$seen');
    expect(near(seen[2], 0, 0, 255), isTrue, reason: '$seen');

    // The lower right corner is noise, so it only stays the same when the picture stands still.
    final noise = [for (var i = 1; i < 20; i++) Offset(.76 + i * .01, .9)];
    final before = await colors(noise);
    await tester.pump(const Duration(seconds: 1));
    expect(await colors(noise), isNot(before));

    // The PC answers a click by taking the permission back.
    await tester.tapAt(tester.getCenter(find.byType(VideoView)));
    await until(
      'the answer to the click',
      () =>
          find.textContaining('does not let this device').evaluate().isNotEmpty,
    );
  });
}
