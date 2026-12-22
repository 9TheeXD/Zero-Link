import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'app_state.dart';
import 'l10n/l10n.dart';
import 'widgets.dart';

enum _Step { scan, paste, pairing, failed }

class ScanPage extends StatefulWidget {
  const ScanPage({super.key, required this.state});

  final AppState state;

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final _link = TextEditingController();
  _Step _step = _Step.scan;
  _Step _source = _Step.scan;
  bool _wrongCode = false;
  bool _linkInvalid = false;
  String _error = '';
  int _cameraTry = 0;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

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

  void _submitLink() {
    final text = _link.text.trim();
    if (isPairingLink(text)) {
      _pair(text);
    } else {
      setState(() => _linkInvalid = true);
    }
  }

  void _show(_Step step) => setState(() {
    _step = step;
    _wrongCode = false;
    _linkInvalid = false;
  });

  Future<void> _pair(String uri) async {
    _source = _step;
    _show(_Step.pairing);
    try {
      await widget.state.pair(uri);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      _error = errorText(e);
      _link.clear();
      _show(_Step.failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.addComputer)),
      body: SafeArea(
        child: switch (_step) {
          _Step.scan => _scan(l10n),
          _Step.paste => _body(_paste(l10n)),
          _Step.pairing => _body([
            Semantics(
              liveRegion: true,
              child: Text(
                l10n.pairing,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            const SizedBox(height: 16),
            if (!MediaQuery.disableAnimationsOf(context))
              const LinearProgressIndicator(),
          ]),
          _Step.failed => _body([
            ..._message(l10n.pairFailed, explainFailure(l10n, _error)),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => _show(_source),
              child: Text(l10n.tryAgain),
            ),
          ]),
        },
      ),
    );
  }

  Widget _body(List<Widget> children) => Align(
    alignment: Alignment.topCenter,
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );

  List<Widget> _message(String title, String body) => [
    Semantics(
      liveRegion: true,
      child: Text(title, style: Theme.of(context).textTheme.headlineSmall),
    ),
    const SizedBox(height: 8),
    Text(body, style: Theme.of(context).textTheme.bodyLarge),
  ];

  Widget _scan(L10n l10n) {
    final colors = Theme.of(context).colorScheme;
    final camera = MobileScanner(
      key: ValueKey(_cameraTry),
      onDetect: _onDetect,
      errorBuilder: (context, error) {
        final denied =
            error.errorCode == MobileScannerErrorCode.permissionDenied;
        return ColoredBox(
          color: colors.surface,
          child: _body([
            ..._message(
              denied ? l10n.cameraDenied : l10n.cameraUnavailable,
              denied ? l10n.cameraDeniedBody : l10n.cameraUnavailableBody,
            ),
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: () => setState(() => _cameraTry++),
              child: Text(l10n.tryAgain),
            ),
          ]),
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
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: Colors.white),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    return Column(
      children: [
        Expanded(child: camera),
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextButton(
            onPressed: () => _show(_Step.paste),
            child: Text(l10n.pasteInstead),
          ),
        ),
      ],
    );
  }

  List<Widget> _paste(L10n l10n) => [
    Text(l10n.pasteHow, style: Theme.of(context).textTheme.bodyLarge),
    const SizedBox(height: 20),
    TextField(
      controller: _link,
      autofocus: true,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: TextInputType.url,
      minLines: 1,
      maxLines: 4,
      decoration: InputDecoration(
        labelText: l10n.pairingLink,
        errorText: _linkInvalid ? l10n.linkInvalid : null,
        suffixIcon: IconButton(
          tooltip: l10n.paste,
          icon: const Icon(Icons.content_paste, size: 20),
          onPressed: () async {
            final data = await Clipboard.getData(Clipboard.kTextPlain);
            if (mounted) _link.text = data?.text ?? '';
          },
        ),
      ),
      onSubmitted: (_) => _submitLink(),
    ),
    const SizedBox(height: 16),
    FilledButton(onPressed: _submitLink, child: Text(l10n.pair)),
    const SizedBox(height: 4),
    TextButton(
      onPressed: () => _show(_Step.scan),
      child: Text(l10n.scanInstead),
    ),
  ];
}
