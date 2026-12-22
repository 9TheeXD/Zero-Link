import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'app_state.dart';
import 'l10n/l10n.dart';
import 'pairing.dart';
import 'widgets.dart';

enum _Step { scan, pairing, failed }

class ScanPage extends StatefulWidget {
  const ScanPage({super.key, required this.state});

  final AppState state;

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  _Step _step = _Step.scan;
  bool _wrongCode = false;
  String _error = '';
  int _cameraTry = 0;

  void _onDetect(BarcodeCapture capture) {
    // More frames can arrive before the camera stops.
    if (_step != _Step.scan) return;
    final codes = [
      for (final code in capture.barcodes)
        if (code.format == BarcodeFormat.qrCode) ?code.rawValue,
    ];
    if (codes.isEmpty) return;
    final ours = codes.where(isPairingLink).firstOrNull;
    if (ours != null) {
      _pair(ours);
    } else if (!_wrongCode) {
      setState(() => _wrongCode = true);
    }
  }

  void _show(_Step step) => setState(() {
    _step = step;
    _wrongCode = false;
  });

  Future<void> _pair(String uri) async {
    _show(_Step.pairing);
    try {
      await widget.state.pair(uri);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      _error = errorText(e);
      _show(_Step.failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final enterInstead = TextButton(
      onPressed: () => Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => EnterCodePage(state: widget.state),
        ),
      ),
      child: Text(l10n.enterInstead),
    );
    return switch (_step) {
      _Step.scan => Scaffold(
        appBar: AppBar(title: Text(l10n.scanCode)),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(child: _camera(l10n)),
              Padding(padding: const EdgeInsets.all(8), child: enterInstead),
            ],
          ),
        ),
      ),
      _Step.pairing => PanelPage(
        title: l10n.scanCode,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(l10n.pairing, style: text.headlineSmall),
            ),
            const SizedBox(height: 16),
            if (!MediaQuery.disableAnimationsOf(context))
              const LinearProgressIndicator(),
          ],
        ),
      ),
      _Step.failed => PanelPage(
        title: l10n.scanCode,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.pairFailed, style: text.headlineSmall),
            const SizedBox(height: 8),
            Failure(_error),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => _show(_Step.scan),
              child: Text(l10n.tryAgain),
            ),
            const SizedBox(height: 4),
            enterInstead,
          ],
        ),
      ),
    };
  }

  Widget _camera(L10n l10n) {
    final theme = Theme.of(context);
    return MobileScanner(
      key: ValueKey(_cameraTry),
      onDetect: _onDetect,
      errorBuilder: (context, error) {
        final denied =
            error.errorCode == MobileScannerErrorCode.permissionDenied;
        return ColoredBox(
          color: theme.colorScheme.surface,
          child: PanelBody(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    denied ? l10n.cameraDenied : l10n.cameraUnavailable,
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  denied ? l10n.cameraDeniedBody : l10n.cameraUnavailableBody,
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 20),
                FilledButton.tonal(
                  onPressed: () => setState(() => _cameraTry++),
                  child: Text(l10n.tryAgain),
                ),
              ],
            ),
          ),
        );
      },
      overlayBuilder: (context, box) {
        final frame = box.biggest.shortestSide * 0.6;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: frame,
              height: frame,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(height: 16),
            Flexible(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 20),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xD9000000),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _wrongCode ? l10n.notOurCode : l10n.scanHow,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
