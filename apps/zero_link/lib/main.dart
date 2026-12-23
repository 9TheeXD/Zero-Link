import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'background.dart';
import 'firewall.dart';
import 'l10n/l10n.dart';
import 'pairing.dart';
import 'shell.dart';
import 'ssh/rust_ssh.dart';
import 'ssh/ssh.dart';
import 'ssh/terminal_prefs.dart';
import 'ssh/themes.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'IBM Plex Sans Thai',
      'Zero Link Mono (IBM Plex Mono and Sans Thai)',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
    yield LicenseEntryWithLineBreaks(
      terminalFonts.skip(1).toList(),
      await rootBundle.loadString('assets/fonts/OFL-mono.txt'),
    );
    yield LicenseEntryWithLineBreaks([
      'Opus',
    ], await rootBundle.loadString('assets/licences/opus.txt'));
    for (final (names, text) in themeLicences) {
      yield LicenseEntryWithLineBreaks([
        for (final name in names) '$name (terminal theme)',
      ], text);
    }
  });
  final state = AppState(
    isMobile: Platform.isAndroid || Platform.isIOS,
    firewall: Platform.isWindows ? Firewall() : null,
    permissions: Platform.isWindows || Platform.isLinux || Platform.isAndroid
        ? {
            Permission.view,
            Permission.control,
            if (!Platform.isAndroid) ...{
              Permission.terminal,
              Permission.files,
              Permission.forward,
            },
          }
        : const {},
    background: Platform.isAndroid || Platform.isIOS ? Background() : null,
  );
  final ssh = RustSsh();
  void begin() {
    if (!state.ready) return;
    state.removeListener(begin);
    ssh.begin();
  }

  state.addListener(begin);
  runApp(ZeroLinkApp(state: state..start(), ssh: ssh));
}

class ZeroLinkApp extends StatefulWidget {
  const ZeroLinkApp({super.key, required this.state, this.ssh});

  final AppState state;
  final SshBackend? ssh;

  @override
  State<ZeroLinkApp> createState() => _ZeroLinkAppState();
}

class _ZeroLinkAppState extends State<ZeroLinkApp> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  AppLifecycleListener? _lifecycle;
  late var _look = _currentLook;

  (String?, String?) get _currentLook =>
      (widget.state.language, widget.state.theme);

  @override
  void initState() {
    super.initState();
    // Before the one of MaterialApp, which takes every link for one of its pages.
    WidgetsBinding.instance.addObserver(this);
    final first = PlatformDispatcher.instance.defaultRouteName;
    WidgetsBinding.instance.addPostFrameCallback((_) => _open(first));
    final state = widget.state..addListener(_onState);
    if (state.isMobile) {
      _lifecycle = AppLifecycleListener(
        onHide: state.onHide,
        onShow: () {
          state.onShow();
          widget.ssh?.wake();
        },
      );
    }
  }

  /// A scanner, or the page behind the QR code, opened this app.
  @override
  Future<bool> didPushRouteInformation(RouteInformation route) async =>
      _open('${route.uri}');

  bool _open(String link) {
    final context = _navigator.currentContext;
    if (!isPairingLink(link) || context == null) return false;
    showDialog<void>(
      context: context,
      builder: (_) => PairLinkDialog(state: widget.state, link: link),
    );
    return true;
  }

  void _onState() {
    if (_look != _currentLook) setState(() => _look = _currentLook);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.state.removeListener(_onState);
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Zero Link',
    navigatorKey: _navigator,
    debugShowCheckedModeBanner: false,
    theme: lightTheme,
    darkTheme: darkTheme,
    themeMode: switch (_look.$2) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    },
    locale: _look.$1 == null ? null : Locale(_look.$1!),
    localizationsDelegates: L10n.localizationsDelegates,
    supportedLocales: L10n.supportedLocales,
    home: Shell(state: widget.state, ssh: widget.ssh),
  );
}
