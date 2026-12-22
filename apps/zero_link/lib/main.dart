import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'client_page.dart';
import 'host_page.dart';
import 'l10n/l10n.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'IBM Plex Sans Thai',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  final isPhone =
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  runApp(ZeroLinkApp(state: AppState(isHost: !isPhone)..start()));
}

class ZeroLinkApp extends StatefulWidget {
  const ZeroLinkApp({super.key, required this.state});

  final AppState state;

  @override
  State<ZeroLinkApp> createState() => _ZeroLinkAppState();
}

class _ZeroLinkAppState extends State<ZeroLinkApp> {
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    final state = widget.state;
    if (!state.isHost) {
      _lifecycle = AppLifecycleListener(
        onHide: state.stopDiscovery,
        onShow: state.recheckConnections,
      );
    }
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Zero-Link',
    debugShowCheckedModeBanner: false,
    theme: lightTheme,
    darkTheme: darkTheme,
    localizationsDelegates: L10n.localizationsDelegates,
    supportedLocales: L10n.supportedLocales,
    home: widget.state.isHost
        ? HostPage(state: widget.state)
        : ClientPage(state: widget.state),
  );
}
