import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'android.dart';
import 'app_state.dart';
import 'background.dart';
import 'camera/camera_page.dart';
import 'extra_display.dart';
import 'firewall.dart';
import 'l10n/l10n.dart';
import 'notices.dart';
import 'pairing.dart';
import 'share.dart';
import 'share_widgets.dart';
import 'shell.dart';
import 'src/rust/api/share.dart' show TransferInfo;
import 'ssh/rust_ssh.dart';
import 'ssh/ssh.dart';
import 'ssh/terminal_prefs.dart';
import 'ssh/themes.dart';
import 'theme.dart';
import 'tray.dart';
import 'update_check.dart' show inFlatpak;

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
    yield LicenseEntryWithLineBreaks([
      'Virtual Display Driver',
    ], await rootBundle.loadString('assets/licences/extra-display.txt'));
    for (final (names, text) in themeLicences) {
      yield LicenseEntryWithLineBreaks([
        for (final name in names) '$name (terminal theme)',
      ], text);
    }
  });
  final state = AppState(
    isMobile: Platform.isAndroid || Platform.isIOS,
    firewall: Platform.isWindows ? Firewall() : null,
    extraDisplay: Platform.isWindows ? ExtraDisplayDriver() : null,
    permissions: {
      Permission.view,
      // A sandbox has no virtual keyboard unless its owner gave it one, and a shell and files of its own,
      // which are not those of this PC.
      if (!inFlatpak || File('/dev/uinput').existsSync()) Permission.control,
      if (Platform.isWindows || Platform.isLinux) ...{
        if (!inFlatpak) ...{Permission.terminal, Permission.files},
        Permission.forward,
        Permission.media,
        Permission.system,
      },
      if (Platform.isAndroid || Platform.isIOS) Permission.camera,
      Permission.clipboard,
      if (Platform.isAndroid && readsNotices) Permission.notices,
    },
    background: Platform.isAndroid || Platform.isIOS ? Background() : null,
    tray: Platform.isWindows || Platform.isLinux ? Tray() : null,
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
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  bool _asking = false;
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _open(first);
      _ask();
      _lookForShared();
    });
    final state = widget.state..addListener(_onState);
    state.sharing
      ..addListener(_ask)
      ..onEnded = _onEnded;
    state.notices.onOpened = (peer) {
      state.tray?.open();
      if (_navigator.currentState case final navigator?) {
        NoticesPage.open(navigator, state, peer);
      }
    };
    state.cameras.addListener(_ask);
    if (Platform.isAndroid) AndroidSharing.onShared = _lookForShared;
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

  /// One after the other, wherever its owner is in the app.
  Future<void> _ask() async {
    final sharing = widget.state.sharing;
    final offer = sharing.offer;
    final context = _navigator.currentContext;
    if (_asking || context == null) return;
    if (offer == null) {
      if (widget.state.cameras.offer case final phone?) {
        _asking = true;
        await askCamera(context, widget.state, phone);
        _asking = false;
        widget.state.cameras.answered();
      }
      return;
    }
    _asking = true;
    final accept = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => OfferDialog(sharing: sharing, offer: offer),
    );
    _asking = false;
    sharing.answer(offer.id, accept ?? false);
  }

  void _onEnded(TransferInfo transfer) {
    final l10n = _l10n;
    if (l10n == null) return;
    final status = transferStatus(
      l10n,
      transfer,
      widget.state.sharing.nameOf(transfer),
    );
    _say('${filesTitle(l10n, transfer)}\n$status');
  }

  L10n? get _l10n => switch (_navigator.currentContext) {
    final context? => L10n.of(context),
    null => null,
  };

  void _say(String text) =>
      _messenger.currentState?.showSnackBar(SnackBar(content: Text(text)));

  /// Files that another Android app shared to this one.
  Future<void> _lookForShared() async {
    if (!Platform.isAndroid) return;
    final kind = await AndroidSharing.shared();
    final context = _navigator.currentContext;
    if (kind == null || context == null || !context.mounted) return;
    final l10n = L10n.of(context);
    if (kind != 'files') return _say(l10n.shareOnlyFiles(l10n.sendClipboard));
    final files = AndroidSharing.takeShared()..ignore();
    final peer = await showDialog<Peer>(
      context: context,
      builder: (_) => ShareToDialog(state: widget.state, files: files),
    );
    if (peer != null) return _say(l10n.shareAsked(peer.name));
    try {
      await Sharing.deleteCopies(await files);
    } catch (_) {
      // There are none.
    }
  }

  void _onState() {
    if (_look != _currentLook) setState(() => _look = _currentLook);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.state.removeListener(_onState);
    widget.state.sharing.removeListener(_ask);
    widget.state.cameras.removeListener(_ask);
    if (Platform.isAndroid) AndroidSharing.onShared = null;
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Zero Link',
    navigatorKey: _navigator,
    scaffoldMessengerKey: _messenger,
    debugShowCheckedModeBanner: false,
    theme: lightTheme,
    darkTheme: _look.$2 == 'black' ? blackTheme : darkTheme,
    themeMode: switch (_look.$2) {
      'light' => ThemeMode.light,
      'dark' || 'black' => ThemeMode.dark,
      _ => ThemeMode.system,
    },
    locale: _look.$1 == null ? null : Locale(_look.$1!),
    localizationsDelegates: L10n.localizationsDelegates,
    supportedLocales: L10n.supportedLocales,
    home: Shell(state: widget.state, ssh: widget.ssh),
  );
}
