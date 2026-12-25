import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zl_video/zl_video.dart';

import '../app_state.dart';
import '../l10n/l10n.dart';
import '../src/rust/api/hid.dart' show HidEvent_Connected, hidSupported;
import '../src/rust/api/link.dart' show DeviceOs;
import '../src/rust/api/screen.dart'
    show DisplaySize, ExtraDisplay, ViewEnd, ViewEvent_Stats;
import '../theme.dart';
import '../widgets.dart';
import 'iphone.dart';
import 'captured_mouse.dart';
import 'controllers.dart';
import 'input_options.dart';
import 'input_prefs.dart';
import 'on_screen_pad.dart';
import 'pad_editor.dart';
import 'remote_screen.dart';
import 'touch_area.dart';
import 'typing.dart';
import 'view_options.dart';

/// Shows the screen of a linked device, and controls it as far as that device allows.
class ViewPage extends StatefulWidget {
  const ViewPage({super.key, required this.state, required this.peer});

  final AppState state;
  final Peer peer;

  static void open(BuildContext context, AppState state, Peer peer) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ViewPage(state: state, peer: peer),
        ),
      );

  @override
  State<ViewPage> createState() => _ViewPageState();
}

class _ViewPageState extends State<ViewPage> with WidgetsBindingObserver {
  static const _window = MethodChannel('zero_link/screen');

  late final _screen = RemoteScreen(widget.state, widget.peer);
  late final _lifecycle = AppLifecycleListener(
    onHide: _screen.onHide,
    onShow: _screen.onShow,
  );
  bool _arranging = false;
  late final _controllers = Controllers(_screen)..onMissing = _explainDriver;
  final _focus = FocusNode();
  final _area = GlobalKey<TouchAreaState>();

  /// On the picture, for a real keyboard, and on the button that leaves it.
  final _keys = FocusNode(), _back = FocusNode();
  final _onPc = const {
    TargetPlatform.windows,
    TargetPlatform.linux,
  }.contains(defaultTargetPlatform);
  late final _toAndroid = widget.peer.os == DeviceOs.android;

  late final _toIphone = widget.peer.os == DeviceOs.ios;

  /// A phone draws no pointer, so there a touchpad would be blind.
  late bool _direct = _onPc || _toAndroid || _toIphone;

  /// The other device gets every finger as it is.
  bool _every = false;
  bool _typing = false, _stats = false;
  bool _keyboardUp = false;
  bool _fullScreen = false;

  /// Whether the keys of the system should go to the other device too, and whether they do now.
  bool _systemKeys = false, _grabbing = false;

  /// The same for the mouse, which then only says how far it goes, as games want it.
  bool _capture = false, _capturing = false;
  late final _pace = PointerPace(widget.state.input);
  final _since = Stopwatch()..start();
  Timer? _hint;

  @override
  void initState() {
    super.initState();
    _screen;
    _lifecycle;
    _controllers;
    _screen.addListener(_onScreen);
    _keys.addListener(_onFocus);
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _window.invokeMethod<void>('keepOn', true).ignore();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ratio = MediaQuery.devicePixelRatioOf(context);
    // A desktop in every pixel of a phone would be too small to read.
    final size = MediaQuery.sizeOf(context) * (_onPc ? ratio : min(ratio, 1.6));
    _screen.setDevice(
      DisplaySize(
        width: size.width.round(),
        height: size.height.round(),
        hz: max(View.of(context).display.refreshRate.round(), 60),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _window.invokeMethod<void>('keepOn', false).ignore();
    _lifecycle.dispose();
    _hint?.cancel();
    if (_fullScreen) PcWindow.fullScreen(false).ignore();
    if (_grabbing) PcWindow.releaseKeys().ignore();
    if (_capturing) PcWindow.releaseMouse().ignore();
    _controllers.dispose();
    _screen.dispose();
    _focus.dispose();
    _keys.dispose();
    _back.dispose();
    super.dispose();
  }

  /// The keyboard can be closed without this page's button.
  @override
  void didChangeMetrics() {
    final up = View.of(context).viewInsets.bottom > 0;
    if (_keyboardUp && !up && _typing) _setTyping(false);
    _keyboardUp = up;
  }

  void _setTyping(bool on) {
    setState(() => _typing = on);
    on ? _focus.requestFocus() : _focus.unfocus();
  }

  bool _controlled = false;

  /// The keyboard goes to the picture as soon as it can do something there.
  void _onScreen() {
    final controlled = _screen.canControl;
    if (controlled && !_controlled && !_typing) _keys.requestFocus();
    _controlled = controlled;
    _grab();
  }

  void _onFocus() {
    if (!_keys.hasFocus) _screen.releaseHeld();
    _grab();
  }

  void _setCapture(bool on) {
    setState(() => _capture = on);
    if (on) _showHint();
    _keys.requestFocus();
    _grab();
  }

  Future<void> _grabMouse() async {
    final wanted = _capture && _keys.hasFocus && _screen.canControl;
    if (wanted == _capturing) return;
    setState(() => _capturing = wanted);
    if (!wanted) return PcWindow.releaseMouse();
    final granted = await PcWindow.captureMouse(
      (by) => _screen.moveBy(_pace.move(by, _since.elapsed)),
    );
    if (granted || !mounted) return;
    setState(() => _capture = _capturing = false);
    final l10n = L10n.of(context);
    _explain(l10n.captureMouse, l10n.captureFailed);
  }

  Future<void> _grab() async {
    _grabMouse().ignore();
    final wanted = _systemKeys && _keys.hasFocus && _screen.canControl;
    if (wanted == _grabbing) return;
    _grabbing = wanted;
    if (!wanted) return PcWindow.releaseKeys();
    final granted = await PcWindow.grabKeys(_screen.pressKey);
    if (!granted && mounted) setState(() => _systemKeys = false);
  }

  void _setSystemKeys(bool on) {
    setState(() => _systemKeys = on);
    if (on) _showHint();
    _keys.requestFocus();
    _grab();
  }

  void _setFullScreen(bool on) {
    setState(() => _fullScreen = on);
    if (on) _showHint();
    PcWindow.fullScreen(on).ignore();
    if (_screen.canControl) _keys.requestFocus();
  }

  void _showHint() {
    _hint?.cancel();
    _hint = Timer(
      const Duration(seconds: 6),
      () => setState(() => _hint = null),
    );
  }

  /// How many times as large each one makes the picture, 0 for the whole screen.
  static final _zoomKeys = {
    PhysicalKeyboardKey.equal: zoomStep,
    PhysicalKeyboardKey.numpadAdd: zoomStep,
    PhysicalKeyboardKey.minus: 1 / zoomStep,
    PhysicalKeyboardKey.numpadSubtract: 1 / zoomStep,
    PhysicalKeyboardKey.digit0: 0.0,
  };

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final keys = HardwareKeyboard.instance;
    final ours =
        event is! KeyUpEvent &&
        keys.isControlPressed &&
        keys.isAltPressed &&
        keys.isShiftPressed;
    if (_zoomKeys[event.physicalKey] case final factor? when ours) {
      _area.currentState?.zoomBy(factor);
      return KeyEventResult.handled;
    }
    if (!_screen.canControl) return KeyEventResult.ignored;
    if (ours &&
        event is KeyDownEvent &&
        event.physicalKey == PhysicalKeyboardKey.keyQ) {
      _leaveKeys();
      return KeyEventResult.handled;
    }
    // A phone has no keyboard layout of its own to turn keys into Thai, for example.
    final character = event.character;
    if ((_toAndroid || _toIphone) &&
        event is! KeyUpEvent &&
        character != null &&
        character.codeUnitAt(0) >= 0x20 &&
        character.codeUnitAt(0) != 0x7f &&
        !keys.isControlPressed &&
        !keys.isAltPressed &&
        !keys.isMetaPressed) {
      _screen.type(character);
      return KeyEventResult.handled;
    }
    return sendKey(_screen, event);
  }

  /// The way out for whoever has only a keyboard: every other key goes to the other device.
  void _leaveKeys() {
    if (_fullScreen) _setFullScreen(false);
    setState(() => _systemKeys = _capture = false);
    _back.requestFocus();
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: darkThemeOf(context),
    child: ListenableBuilder(
      listenable: _screen,
      builder: (context, _) => Scaffold(
        body: SafeArea(
          child: _captured(
            LayoutBuilder(
              builder: (context, constraints) {
                // Beside the picture on a phone held sideways, where height is scarce.
                final beside =
                    constraints.maxWidth > constraints.maxHeight * 1.2;
                return Flex(
                  direction: beside ? Axis.horizontal : Axis.vertical,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          Expanded(child: _picture(context)),
                          if (_typing && _screen.canControl)
                            ScreenKeys(_screen),
                        ],
                      ),
                    ),
                    _toolbar(context, beside),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );

  Widget _captured(Widget page) => Stack(
    fit: StackFit.expand,
    children: [page, if (_capturing) CapturedMouse(_screen)],
  );

  Widget _picture(BuildContext context) {
    final l10n = L10n.of(context);
    final showing = _screen.phase == ViewPhase.showing;
    return Stack(
      fit: StackFit.expand,
      children: [
        Focus(
          focusNode: _keys,
          skipTraversal: !_screen.canControl,
          onKeyEvent: _onKey,
          child: TouchArea(
            key: _area,
            screen: _screen,
            direct: _direct && !_capturing,
            every: _every,
            label: l10n.screenOf(widget.peer.name),
            onMouseDown: _keys.requestFocus,
          ),
        ),
        if (_typing && _screen.canControl)
          Positioned(
            left: 0,
            bottom: 0,
            child: TypingField(screen: _screen, focus: _focus),
          ),
        ListenableBuilder(
          listenable: _controllers,
          builder: (context, _) => Stack(
            children: [
              if (_arranging)
                PadEditor(
                  widget.state.input,
                  onDone: () => setState(() => _arranging = false),
                )
              else if (_controllers.shown && _screen.canControl)
                Padding(
                  padding: OnScreenPad.margin,
                  child: OnScreenPad(_controllers, widget.state.input),
                ),
              if (_controllers.noGyro)
                Align(
                  alignment: Alignment.topCenter,
                  child: IgnorePointer(child: _Note(l10n.gyroMissing)),
                ),
            ],
          ),
        ),
        if (!showing) _Phase(screen: _screen),
        if (showing && _stats && _screen.stats != null)
          Align(
            alignment: Alignment.topLeft,
            child: IgnorePointer(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: _Note(_statsLine(l10n)),
              ),
            ),
          ),
        if (_screen.canControl && _hint != null)
          Align(
            alignment: Alignment.topCenter,
            child: IgnorePointer(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Semantics(
                  liveRegion: true,
                  child: _Note(
                    _capture
                        ? l10n.mouseCaptured(widget.peer.name)
                        : l10n.keysGoThere(widget.peer.name),
                  ),
                ),
              ),
            ),
          ),
        if (showing && _screen.protected != 0)
          Align(
            alignment: Alignment.bottomCenter,
            child: _Protected(
              screen: _screen,
              onUse: () {
                _screen.useProtected();
                if (_onPc) _keys.requestFocus();
              },
            ),
          )
        else if (showing && _screen.inputBlocked)
          Align(
            alignment: Alignment.bottomCenter,
            child: IgnorePointer(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Semantics(
                  liveRegion: true,
                  child: _Note(switch (widget.peer.os) {
                    DeviceOs.linux => l10n.inputBlockedLinux(widget.peer.name),
                    DeviceOs.android => l10n.inputBlockedAndroid(
                      widget.peer.name,
                      l10n.controlTitle,
                    ),
                    _ => l10n.inputBlocked(l10n.guardTitle, widget.peer.name),
                  }),
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _statsLine(L10n l10n) {
    final ViewEvent_Stats(
      :fps,
      :bitsPerSecond,
      :transferMicros,
      :decodeMicros,
      :hevc,
    ) = _screen.stats!;
    final line = l10n.statsLine(
      fps.round().toString(),
      (bitsPerSecond / 1e6).toStringAsFixed(1),
      formatMillis(transferMicros + (widget.peer.rttMicros ?? 0) ~/ 2),
      formatMillis(decodeMicros),
    );
    return '${hevc ? 'HEVC' : 'H.264'} · $line';
  }

  Widget _toolbar(BuildContext context, bool beside) {
    final l10n = L10n.of(context);
    final colors = Theme.of(context).colorScheme;
    final showing = _screen.phase == ViewPhase.showing;
    final extra = _screen.arranged?.extra ?? ExtraDisplay.unsupported;

    /// One of the three buttons that Android has.
    Widget android(String label, Widget icon, VoidCallback press) => IconButton(
      onPressed: press,
      tooltip: label,
      iconSize: 18,
      color: colors.onSurface,
      icon: icon,
    );
    final buttons = [
      IconButton(
        focusNode: _back,
        onPressed: () => Navigator.of(context).pop(),
        tooltip: l10n.back,
        color: colors.onSurface,
        icon: const Icon(Icons.arrow_back),
      ),
      if (_screen.canControl && _toAndroid) ...[
        android(
          l10n.androidBack(widget.peer.name),
          const RotatedBox(quarterTurns: 2, child: Icon(Icons.play_arrow)),
          () => _screen.tapKey(Keys.escape),
        ),
        android(
          l10n.androidHome(widget.peer.name),
          const Icon(Icons.circle),
          () => _screen.tapKey(Keys.win),
        ),
        android(
          l10n.androidRecents(widget.peer.name),
          const Icon(Icons.square),
          _screen.showRecents,
        ),
      ],
      if (showing && _toIphone && widget.peer.allowed.control)
        ..._bluetooth(l10n, colors),
      if (showing && _onPc)
        IconButton(
          onPressed: () => _setFullScreen(!_fullScreen),
          tooltip: _fullScreen ? l10n.leaveFullScreen : l10n.fullScreen,
          color: colors.onSurface,
          icon: Icon(_fullScreen ? Icons.fullscreen_exit : Icons.fullscreen),
        ),
      if (_screen.canControl && _onPc) ...[
        IconButton(
          onPressed: () => _setSystemKeys(!_systemKeys),
          tooltip: _systemKeys ? l10n.keepSystemKeys : l10n.sendSystemKeys,
          isSelected: _systemKeys,
          color: _systemKeys ? colors.primary : colors.onSurface,
          icon: const Icon(Icons.keyboard),
        ),
        // Android has no pointer that goes by steps.
        if (!_toAndroid)
          IconButton(
            onPressed: () => _setCapture(true),
            tooltip: l10n.captureMouse,
            color: colors.onSurface,
            icon: const Icon(Icons.mouse),
          ),
      ] else if (_screen.canControl) ...[
        IconButton(
          onPressed: () => _setTyping(!_typing),
          tooltip: l10n.keyboard,
          isSelected: _typing,
          color: _typing ? colors.primary : colors.onSurface,
          icon: Icon(_typing ? Icons.keyboard_hide : Icons.keyboard),
        ),
        if (!_toAndroid && !_toIphone)
          IconButton(
            onPressed: () => setState(() {
              _direct = !_direct;
              _every = false;
            }),
            tooltip: _direct ? l10n.useTouchpad : l10n.useTouch,
            color: colors.onSurface,
            icon: Icon(_direct ? Icons.touch_app : Icons.mouse),
          ),
      ] else if (showing && !(_toIphone && widget.peer.allowed.control))
        IconButton(
          onPressed: () => _explain(
            l10n.viewOnly,
            l10n.viewOnlyHow(widget.peer.name, l10n.controlTitle),
          ),
          tooltip: l10n.viewOnly,
          color: colors.onSurface,
          icon: const Icon(Icons.lock_outline),
        ),
      if (showing)
        IconButton(
          onPressed: _screen.toggleSound,
          tooltip: _screen.state.sound ? l10n.turnSoundOff : l10n.turnSoundOn,
          color: colors.onSurface,
          icon: Icon(_screen.state.sound ? Icons.volume_up : Icons.volume_off),
        ),
      if (showing &&
          (_screen.displays.length > 1 || extra != ExtraDisplay.unsupported))
        PopupMenuButton<VoidCallback>(
          tooltip: l10n.chooseDisplay,
          iconSize: 22,
          icon: const Icon(Icons.monitor),
          onSelected: (run) => run(),
          itemBuilder: (_) => [
            for (final display in _screen.displays)
              CheckedPopupMenuItem(
                value: () => _screen.show(display),
                checked: display.id == _screen.display?.id,
                child: Text(
                  '${display.name}\n${display.width} × ${display.height}',
                ),
              ),
            if (extra != ExtraDisplay.unsupported &&
                _screen.displays.isNotEmpty)
              const PopupMenuDivider(),
            if (_screen.canAdd)
              PopupMenuItem(
                enabled: !_screen.arranging,
                value: _addExtra,
                child: Text(l10n.addExtraDisplay),
              ),
            if (_screen.removable != null)
              PopupMenuItem(
                enabled: !_screen.arranging,
                value: () => _changed(_screen.removeExtra()),
                child: Text(l10n.removeExtraDisplay),
              ),
          ],
        ),
      IconButton(
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) =>
              Theme(data: darkThemeOf(context), child: ViewOptions(_screen)),
        ),
        tooltip: l10n.viewOptions,
        color: colors.onSurface,
        icon: const Icon(Icons.tune),
      ),
      if (showing)
        PopupMenuButton<VoidCallback>(
          tooltip: l10n.more,
          iconSize: 22,
          icon: const Icon(Icons.more_vert),
          onSelected: (run) => run(),
          itemBuilder: (_) => [
            _ZoomRow(_area.currentState!),
            CheckedPopupMenuItem(
              value: () => setState(() => _stats = !_stats),
              checked: _stats,
              child: Text(l10n.showSpeed),
            ),
            if (_screen.takesFingers)
              CheckedPopupMenuItem(
                value: () => setState(() => _every = !_every),
                checked: _every,
                child: Text(l10n.everyFinger),
              ),
            if (_screen.takesControllers && !_onPc)
              CheckedPopupMenuItem(
                value: () => _controllers.show(!_controllers.shown),
                checked: _controllers.shown,
                child: Text(l10n.showController),
              ),
            if (_controllers.shown)
              PopupMenuItem(value: _arrange, child: Text(l10n.padEdit)),
            PopupMenuItem(value: _inputOptions, child: Text(l10n.inputOptions)),
            PopupMenuItem(
              value: () => _explain(
                _onPc ? l10n.mouseAndKeys : l10n.gestures,
                _gestures(l10n),
              ),
              child: Text(_onPc ? l10n.mouseAndKeys : l10n.gestures),
            ),
          ],
        ),
    ];
    return Material(
      color: colors.surfaceContainerLow,
      child: SingleChildScrollView(
        scrollDirection: beside ? Axis.vertical : Axis.horizontal,
        padding: const EdgeInsets.all(2),
        child: Flex(
          direction: beside ? Axis.vertical : Axis.horizontal,
          children: buttons,
        ),
      ),
    );
  }

  void _inputOptions() => showDialog<void>(
    context: context,
    builder: (_) => Theme(
      data: darkTheme,
      child: InputOptions(
        widget.state.input,
        pointer: _screen.canControl && !_toAndroid,
        controller: !_onPc && _screen.takesControllers,
        onArrange: _arrange,
      ),
    ),
  );

  void _arrange() => setState(() {
    _typing = false;
    _arranging = true;
  });

  List<Widget> _bluetooth(L10n l10n, ColorScheme colors) {
    final name = widget.peer.name;
    final connected = _screen.bluetooth is HidEvent_Connected;
    final finger = _screen.asFinger;
    return [
      if (_screen.canControl) ...[
        IconButton(
          onPressed: () => _screen.tapKey(Keys.win),
          tooltip: l10n.androidHome(name),
          color: colors.onSurface,
          icon: const Icon(Icons.home_outlined),
        ),
        IconButton(
          onPressed: () {
            _screen.useAsFinger(!finger);
            setState(() => _direct = _onPc || !finger);
          },
          tooltip: finger ? l10n.iphoneAsMouse : l10n.iphoneAsFinger,
          color: colors.onSurface,
          icon: Icon(finger ? Icons.touch_app : Icons.mouse),
        ),
      ],
      IconButton(
        onPressed: hidSupported()
            ? () => showDialog<void>(
                context: context,
                builder: (_) =>
                    Theme(data: darkTheme, child: BluetoothSetup(_screen)),
              )
            : () => _explain(l10n.viewOnly, l10n.iphoneNotFromHere(name)),
        tooltip: l10n.iphoneControl(name),
        isSelected: connected,
        color: connected ? colors.primary : colors.onSurface,
        icon: Icon(connected ? Icons.bluetooth_connected : Icons.bluetooth),
      ),
    ];
  }

  Future<void> _addExtra() async {
    final l10n = L10n.of(context);
    final name = widget.peer.name;
    final now = _screen.arranged;
    if (now?.extra == ExtraDisplay.notInstalled) {
      return _explain(
        l10n.addExtraDisplay,
        l10n.extraNotInstalled(name, l10n.extraDisplay),
      );
    }
    // Only its owner can agree to more.
    if (now != null && now.extras.isNotEmpty && !now.more) {
      return _explain(
        l10n.addExtraDisplay,
        l10n.extrasAllUsed(name, l10n.extraDisplay),
      );
    }
    await _changed(_screen.addExtra());
  }

  Future<void> _changed(Future<void> change) async {
    final l10n = L10n.of(context);
    await change;
    if (_screen.arrangeError case final error? when mounted) {
      _explain(l10n.extraFailed(widget.peer.name), error);
    }
  }

  void _explainDriver() {
    final l10n = L10n.of(context);
    final name = widget.peer.name;
    _explain(
      l10n.controllerMissing(name),
      [
        l10n.controllerNeeds(name),
        l10n.controllerDriverWhy,
        ?controllerDriverPage?.toString(),
      ].join('\n\n'),
      // The page is of use on the PC that needs it, and a phone is not one.
      page: _onPc ? controllerDriverPage : null,
    );
  }

  String _gestures(L10n l10n) => [
    if (!_screen.canControl)
      _onPc ? l10n.screenGesturesViewMouse : l10n.screenGesturesView
    else if (_every)
      l10n.screenGesturesEvery
    else if (_onPc)
      l10n.screenGesturesMouse
    else if (_toAndroid)
      l10n.screenGesturesAndroid
    else if (_toIphone && _direct)
      l10n.iphoneGestures
    else if (_direct)
      l10n.screenGesturesTouch
    else
      l10n.screenGesturesTouchpad,
    if (_screen.canControl && _toIphone)
      l10n.iphoneKeys
    else if (_screen.canControl && !_onPc && !_toAndroid)
      l10n.screenGesturesKeys,
    if (_screen.takesPens) l10n.screenGesturesPen,
    if (_screen.takesControllers)
      _onPc ? l10n.controllerHow : l10n.controllerHowPhone,
  ].join('\n');

  void _explain(String title, String body, {Uri? page}) => showDialog<void>(
    context: context,
    builder: (context) => Theme(
      data: darkThemeOf(context),
      child: AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: SelectableText(body)),
        actions: [
          if (page != null)
            TextButton(
              onPressed: () => launchUrl(
                page,
                mode: LaunchMode.externalApplication,
              ).ignore(),
              child: Text(L10n.of(context).checkPage),
            ),
          TextButton(
            autofocus: byKeyboard,
            onPressed: () => Navigator.pop(context),
            child: Text(L10n.of(context).close),
          ),
        ],
      ),
    ),
  );
}

/// Stays open, to zoom in several steps while looking at the picture.
class _ZoomRow extends PopupMenuEntry<VoidCallback> {
  const _ZoomRow(this.area);

  final TouchAreaState area;

  @override
  double get height => kMinInteractiveDimension;

  @override
  bool represents(VoidCallback? value) => false;

  @override
  State<_ZoomRow> createState() => _ZoomRowState();
}

class _ZoomRowState extends State<_ZoomRow> {
  Widget _button(String label, IconData icon, double factor) => IconButton(
    onPressed: () {
      // The view can have ended behind the menu.
      if (widget.area.mounted) setState(() => widget.area.zoomBy(factor));
    },
    tooltip: label,
    color: Theme.of(context).colorScheme.onSurface,
    icon: Icon(icon),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _button(l10n.zoomOut, Icons.zoom_out, 1 / zoomStep),
        Semantics(
          liveRegion: true,
          child: Text('${(widget.area.zoom * 100).round()}%'),
        ),
        _button(l10n.zoomIn, Icons.zoom_in, zoomStep),
        _button(l10n.wholeScreen, Icons.fit_screen, 0),
      ],
    );
  }
}

/// Nothing done here reaches a protected screen before the person here agreed to use this one: the
/// picture could be a false one, made to get a click on a question behind it.
class _Protected extends StatelessWidget {
  const _Protected({required this.screen, required this.onUse});

  final RemoteScreen screen;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final name = screen.peer.name;
    if (screen.usesProtected) {
      return IgnorePointer(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Semantics(
            liveRegion: true,
            child: _Note(l10n.protectedUsed(name)),
          ),
        ),
      );
    }
    return SingleChildScrollView(
      reverse: true,
      padding: const EdgeInsets.all(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Material(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    l10n.protectedAsk(name),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton(onPressed: onUse, child: Text(l10n.protectedUse)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A line over the picture.
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: colors.onSurface),
        ),
      ),
    );
  }
}

/// What to know and do while there is no picture.
class _Phase extends StatelessWidget {
  const _Phase({required this.screen});

  final RemoteScreen screen;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final name = screen.peer.name;
    final ended = screen.phase == ViewPhase.ended;
    final (title, body) = switch (screen.phase) {
      ViewPhase.lost => (l10n.screenLost(name), l10n.screenRelinking),
      ViewPhase.ended => switch (screen.end!) {
        ViewEnd.notAllowed => (
          l10n.screenNotAllowed(name),
          l10n.screenAllowHow(name, l10n.viewTitle),
        ),
        ViewEnd.busy => (l10n.screenBusy(name), l10n.screenBusyHow),
        ViewEnd.unsupported => (l10n.screenUnsupported(name), null),
        ViewEnd.notInFront => (
          l10n.screenNotInFront(name),
          l10n.screenNotInFrontHow(name),
        ),
        ViewEnd.stopped => (l10n.screenStopped(name), null),
        ViewEnd.linkLost => (l10n.screenLost(name), null),
        ViewEnd.failed => (l10n.screenFailed(name), null),
      },
      _ => (l10n.screenOpening(name), null),
    };
    final failed = ended && screen.end == ViewEnd.failed;
    final error = screen.phase == ViewPhase.opening
        ? null
        : screen.peer.connectError;
    return ColoredBox(
      // The last picture stays in sight behind a lost link.
      color: theme.colorScheme.surface.withValues(alpha: ended ? 1 : 0.85),
      child: PanelBody(
        child: Semantics(
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!ended) ...[
                const SizedBox.square(
                  dimension: 28,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
                const SizedBox(height: 16),
              ],
              Text(title, style: theme.textTheme.titleLarge),
              if (body != null) ...[
                const SizedBox(height: 8),
                Text(body, style: theme.textTheme.bodyLarge),
              ],
              if (failed && screen.detail.isNotEmpty) ...[
                const SizedBox(height: 8),
                SelectableText(screen.detail, style: theme.textTheme.bodySmall),
              ] else if (error != null) ...[
                const SizedBox(height: 12),
                Failure(error),
              ],
              if (ended && screen.end != ViewEnd.unsupported) ...[
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: screen.open,
                  child: Text(l10n.tryAgain),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
