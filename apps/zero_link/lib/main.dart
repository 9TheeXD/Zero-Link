import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'firewall.dart';
import 'home_page.dart';
import 'l10n/l10n.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'IBM Plex Sans Thai',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  final state = AppState(
    isMobile: Platform.isAndroid || Platform.isIOS,
    firewall: Platform.isWindows ? Firewall() : null,
  );
  runApp(ZeroLinkApp(state: state..start()));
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
    if (state.isMobile) {
      _lifecycle = AppLifecycleListener(
        onHide: state.onHide,
        onShow: state.onShow,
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
    home: HomePage(state: widget.state),
  );
}
