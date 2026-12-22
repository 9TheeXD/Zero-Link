import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zl_video/zl_video.dart';

void main() {
  testWidgets('fits the picture, crops the padding, follows the app', (
    tester,
  ) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('zl_video'),
      (call) async {
        calls.add('${call.method} ${call.arguments}');
        return call.method == 'create' ? 7 : null;
      },
    );
    final texture = await VideoTexture.create();
    expect(texture.id, 7);

    await tester.pumpWidget(
      Center(
        child: SizedBox(
          width: 480,
          height: 600,
          child: VideoView(texture: texture, size: const Size(1920, 1080)),
        ),
      ),
    );
    // 480 x 270 is visible in the middle. 1088 lines at a quarter of their size are 272.
    final shown = tester.getRect(find.byType(ClipRect));
    expect(shown, const Rect.fromLTWH(160, 165, 480, 270));
    final whole = tester.getRect(find.byType(Texture));
    expect(whole, const Rect.fromLTWH(160, 165, 480, 272));

    for (final state in [
      AppLifecycleState.resumed,
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await texture.dispose();
    expect(calls, ['create null', 'hide 7', 'show 7', 'dispose 7']);
  });
}
