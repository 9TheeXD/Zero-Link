import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zero_link/android.dart';
import 'package:zero_link/app_state.dart';
import 'package:zero_link/background.dart';
import 'package:zero_link/main.dart';
import 'package:zero_link/ssh/rust_ssh.dart';
import 'package:zl_video/zl_video.dart';

/// Run on an emulator or simulator against `the_pc_of_the_phone_test` in rust/src/screen/tests.rs on
/// the machine around it.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late final AppState state;
  setUpAll(() async {
    state = AppState(
      isMobile: true,
      background: Platform.isAndroid ? Background() : null,
    );
    AppLifecycleListener(onHide: state.onHide, onShow: state.onShow);
    await state.start();
    state.setLanguage('en');
  });

  testWidgets('pairs with a real host, sees its screen and clicks on it', (
    tester,
  ) async {
    Future<void> until(String what, bool Function() done) =>
        waitFor(tester, what, done);

    expect(state.startError, isNull);
    final boundary = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: ZeroLinkApp(state: state),
      ),
    );

    await state.pair(link(const String.fromEnvironment('PAIRING_URI_HEX')));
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

  testWidgets('keeps the key of the SSH vault in its keystore', (_) async {
    final ssh = RustSsh();
    await ssh.begin();
    expect(ssh.problem, isNull);
    final again = RustSsh();
    await again.begin();
    expect(again.problem, isNull);
    expect(again.deviceKey!.fingerprint, ssh.deviceKey!.fingerprint);
  });

  const viewer = String.fromEnvironment('VIEWER_URI_HEX');
  testWidgets('is seen and controlled by `the_viewer_of_the_phone_test`', (
    tester,
  ) async {
    // Tests ignore real touches otherwise.
    binding.shouldPropagateDevicePointerEvents = true;
    await tester.pumpWidget(const SizedBox());
    await state.pair(link(viewer));
    final pc = state.peers.singleWhere((p) => p.name == 'test-viewer');
    await waitFor(tester, 'what lets it tap and type', () {
      AndroidSharing.canControl().then((on) => _canControl = on);
      return _canControl;
    });
    final page = GlobalKey<_TouchedState>();
    await tester.pumpWidget(MaterialApp(home: _Touched(key: page)));
    await state.setPermission(pc, Permission.view, true);
    await state.setPermission(pc, Permission.control, true);
    await state.setPermission(pc, Permission.clipboard, true);

    int step() => page.currentState!.step;
    for (var done = 0; done < 6; done++) {
      await waitFor(tester, 'step ${done + 1}', () => step() > done, 1200);
    }
    // On a slow phone the first Back comes before the keyboard, which then covers the place of the last tap.
    debugPrint('Keyboard at the turn: ${tester.view.viewInsets.bottom}');
    FocusManager.instance.primaryFocus?.unfocus();
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
    ]);
    await waitFor(tester, 'the last tap', () => step() == 7, 1200);
    // It goes by itself: here at once, and behind other apps through Shizuku.
    Future<void> copy(String text) =>
        Clipboard.setData(ClipboardData(text: text));
    await waitFor(tester, 'its clipboard', () => pc.allowed.clipboard);
    await copy(controllable ? 'in front' : 'in front, then behind');
    // The end of the control clears the clipboard, as text was typed through it.
    await tester.pump(const Duration(seconds: 2));
    await state.setPermission(pc, Permission.view, false);
    // Now `tools/android-link-test.sh` leaves the app and turns the screen off for a while. There are
    // no frames to pump, and the viewer ends the link when it has seen enough.
    Future<void> second() => Future<void>.delayed(const Duration(seconds: 1));
    var behind = false;
    while (pc.status == PeerStatus.connected) {
      await second();
      if (!behind && !binding.framesEnabled) {
        behind = true;
        await second();
        await copy('behind');
      }
    }
    while (!binding.framesEnabled) {
      await second();
    }
    binding.shouldPropagateDevicePointerEvents = false;
  }, skip: viewer.isEmpty);
}

bool _canControl = false;

Future<void> waitFor(
  WidgetTester tester,
  String what,
  bool Function() done, [
  int tenths = 300,
]) async {
  for (var i = 0; !done(); i++) {
    final view = tester.view;
    expect(
      i,
      lessThan(tenths),
      reason:
          'waited in vain for $what on ${view.physicalSize} '
          'with a keyboard of ${view.viewInsets.bottom}',
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Through a shell and adb, `&` does not survive, so CI passes the links in hex.
String link(String hex) => String.fromCharCodes([
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
]);

/// Answers what is done to it with another colour at the top.
class _Touched extends StatefulWidget {
  const _Touched({super.key});

  @override
  State<_Touched> createState() => _TouchedState();
}

class _TouchedState extends State<_Touched> {
  static const _colors = [
    Color(0xffff0000),
    Color(0xff00ff00),
    Color(0xff0000ff),
    Color(0xffffff00),
    Color(0xffff00ff),
    Color(0xff00ffff),
    Color(0xffffffff),
    Color(0xff000000),
  ];

  int step = 0;

  /// Only the next one: a step that is out of order counts for nothing.
  void reach(int next) {
    if (next == step + 1) setState(() => step = next);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (_, _) => reach(6),
    child: Scaffold(
      resizeToAvoidBottomInset: false,
      body: Column(
        children: [
          Expanded(
            flex: 20,
            child: ColoredBox(
              color: _colors[step],
              child: const SizedBox.expand(),
            ),
          ),
          Expanded(
            flex: 15,
            child: TextField(
              onTap: () => reach(4),
              onChanged: (text) {
                if (text.endsWith('สวัสดี 👋')) reach(5);
              },
            ),
          ),
          Expanded(
            flex: 15,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => reach(step == 6 ? 7 : 1),
              onLongPress: () => reach(2),
              child: const SizedBox.expand(),
            ),
          ),
          Expanded(
            flex: 10,
            child: NotificationListener<ScrollUpdateNotification>(
              onNotification: (scroll) {
                if (scroll.metrics.pixels > 50) reach(3);
                return true;
              },
              child: ListView(
                children: [for (var i = 0; i < 50; i++) Text('$i')],
              ),
            ),
          ),
          const Spacer(flex: 40),
        ],
      ),
    ),
  );
}
