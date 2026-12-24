import 'dart:ffi' hide Size;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:zl_video/zl_video.dart';

/// `tool/emulator_test.sh` runs this, with crates/core-media/src/android/texture_test.rs as the
/// library.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final rust = DynamicLibrary.open('librust_lib_zero_link.so');
  final play = rust
      .lookupFunction<Void Function(Int64, Int32), void Function(int, int)>(
        'test_play',
      );
  final stop = rust.lookupFunction<Void Function(), void Function()>(
    'test_stop',
  );
  final shown = rust.lookupFunction<Int32 Function(), int Function()>(
    'test_shown',
  );
  final keyframesAsked = rust.lookupFunction<Int32 Function(), int Function()>(
    'test_keyframes_asked',
  );

  testWidgets('decoded frames reach the texture', (tester) async {
    Future<void> framesShown(int count) async {
      final target = shown() + count;
      for (var i = 0; shown() < target; i++) {
        expect(shown(), isNot(-1), reason: 'the decoder gave up');
        expect(i, lessThan(300), reason: 'only ${shown()} of $target frames');
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    final boundary = GlobalKey();
    Future<List<Color>> halves(VideoTexture texture, Size size) async {
      await tester.pumpWidget(
        Center(
          child: RepaintBoundary(
            key: boundary,
            child: VideoView(texture: texture, size: size),
          ),
        ),
      );
      await framesShown(5);
      await tester.pump();
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await render.toImage();
      final pixels = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      Color at(double x) {
        final row = image.height ~/ 2, column = (image.width * x).toInt();
        final offset = (row * image.width + column) * 4;
        final rgba = pixels!.buffer.asUint8List(offset, 4);
        return Color.fromARGB(rgba[3], rgba[0], rgba[1], rgba[2]);
      }

      return [at(0.25), at(0.75)];
    }

    Matcher closeToColor(int red, int green, int blue) => predicate<Color>(
      (c) =>
          (c.r * 255 - red).abs() < 60 &&
          (c.g * 255 - green).abs() < 60 &&
          (c.b * 255 - blue).abs() < 60,
      'about $red, $green, $blue',
    );

    final texture = await VideoTexture.create();
    play(texture.id, 0);
    await framesShown(20);
    var [left, right] = await halves(texture, const Size(320, 180));
    expect(left, closeToColor(255, 0, 0));
    expect(right, closeToColor(0, 255, 0));

    // The sharer changes its resolution.
    play(texture.id, 1);
    await framesShown(20);
    [left, right] = await halves(texture, const Size(640, 360));
    expect(left, closeToColor(0, 0, 255));
    expect(right, closeToColor(255, 255, 255));

    // HEVC, coded in 320 x 176.
    play(texture.id, 2);
    await framesShown(20);
    [left, right] = await halves(texture, const Size(312, 170));
    expect(left, closeToColor(255, 0, 0));
    expect(right, closeToColor(0, 255, 0));
    play(texture.id, 1);
    await framesShown(20);

    // To the background and back.
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await Future<void>.delayed(const Duration(seconds: 1));
    final hidden = shown(), asked = keyframesAsked();
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(shown(), hidden, reason: 'nothing may be decoded while hidden');
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await framesShown(20);
    expect(keyframesAsked(), asked + 1);
    [left, right] = await halves(texture, const Size(640, 360));
    expect(left, closeToColor(0, 0, 255));

    // The decoder has to survive losing its texture first.
    await texture.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    stop();
    expect(shown(), isNot(-1));
  });
}
