import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'app_state.dart';
import 'cards.dart';
import 'l10n/l10n.dart';
import 'scan_page.dart';
import 'src/rust/api/link.dart' show HostInfo;
import 'widgets.dart';

/// This device's code, for the other device to scan or type.
class ShowCode extends StatefulWidget {
  const ShowCode({super.key, required this.state});

  final AppState state;

  @override
  State<ShowCode> createState() => _ShowCodeState();
}

class _ShowCodeState extends State<ShowCode> {
  @override
  void initState() {
    super.initState();
    widget.state.showCode();
  }

  @override
  void dispose() {
    widget.state.hideCode();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.state,
    builder: (context, _) => _content(context),
  );

  Widget _content(BuildContext context) {
    final state = widget.state;
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final muted = text.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final code = state.pairingCode;
    final left = code?.expires.difference(state.now()).inSeconds.clamp(0, 300);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.showCodeHow, style: muted),
        const SizedBox(height: 16),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: AspectRatio(
              aspectRatio: 1,
              child: code == null
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: theme.colorScheme.outline),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            !state.pairingCodeFailed
                                ? l10n.starting
                                : state.host!.addresses.isEmpty
                                ? l10n.codeNeedsNetwork
                                : l10n.codeFailed,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    )
                  : _QrCode(code.uri),
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (code != null)
          if (code.digits case final digits?)
            Semantics(
              label: l10n.digitsSpoken(digits.split('').join(' ')),
              excludeSemantics: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${digits.substring(0, 3)} ${digits.substring(3)}',
                  style: text.displaySmall?.copyWith(
                    fontSize: 44,
                    letterSpacing: 3,
                  ),
                ),
              ),
            )
          else
            Semantics(
              liveRegion: true,
              child: Text(l10n.digitsLocked, style: text.bodyMedium),
            ),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            if (left != null)
              Text(
                l10n.codeExpires(
                  '${left ~/ 60}:${'${left % 60}'.padLeft(2, '0')}',
                ),
                style: text.bodyMedium,
              ),
            TextButton.icon(
              onPressed: () => state.newPairingCode(byUser: true),
              icon: const Icon(Icons.refresh, size: 20),
              label: Text(l10n.newCode),
            ),
          ],
        ),
        if (code?.digits != null) ...[
          const SizedBox(height: 12),
          Text(l10n.addressWithDigits, style: muted),
          Addresses(state.host!, style: text.titleMedium),
        ],
        if (state.isMobile) ...[
          const SizedBox(height: 12),
          Text(l10n.keepOpen, style: muted),
        ],
      ],
    );
  }
}

/// Dark on white in both themes: many scanners can't read an inverted code.
class _QrCode extends StatelessWidget {
  const _QrCode(this.data);

  final String data;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: QrImageView(
        data: data,
        backgroundColor: Colors.white,
        // The standard asks for a quiet zone of four modules; this holds from version 4 up.
        padding: EdgeInsets.all(box.maxWidth * 0.09),
        semanticsLabel: L10n.of(context).pairingCode,
      ),
    ),
  );
}

/// Always with the port, which differs from device to device.
class Addresses extends StatelessWidget {
  const Addresses(this.host, {super.key, this.style});

  final HostInfo host;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final style = this.style ?? Theme.of(context).textTheme.bodyMedium;
    return Wrap(
      spacing: 16,
      children: [
        for (final address in host.addresses)
          SelectableText(
            '${address.contains(':') ? '[$address]' : address}:${host.port}',
            style: style,
          ),
      ],
    );
  }
}

class NearbyCard extends StatelessWidget {
  const NearbyCard({super.key, required this.device, required this.onPick});

  final NearbyDevice device;
  final ValueChanged<NearbyDevice> onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return EntityCard(
      tile: deviceTile(device.os, device.kind),
      title: device.name,
      // Tells devices of the same name apart.
      line: device.addresses.first,
      onTap: () => onPick(device),
      trailing: FilledButton.tonal(
        onPressed: () => onPick(device),
        child: Text(l10n.pair, semanticsLabel: '${l10n.pair} ${device.name}'),
      ),
    );
  }
}

/// Pairs by the six digits on another device: a found one, or one at a typed address.
class EnterCode extends StatefulWidget {
  const EnterCode({
    super.key,
    required this.state,
    required this.target,
    required this.onTarget,
    required this.onDone,
    this.onScan,
    this.listNearby = true,
  });

  final AppState state;
  final NearbyDevice? target;
  final ValueChanged<NearbyDevice?> onTarget;
  final VoidCallback onDone;

  /// Null without a camera.
  final VoidCallback? onScan;

  /// False when the same screen already lists them.
  final bool listNearby;

  @override
  State<EnterCode> createState() => _EnterCodeState();
}

class _EnterCodeState extends State<EnterCode> {
  bool _byAddress = false;

  void _back() {
    setState(() => _byAddress = false);
    widget.onTarget(null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final state = widget.state;
    final target = widget.target;
    if (target == null && !_byAddress) {
      return ListenableBuilder(
        listenable: state,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.listNearby ? l10n.enterCodeHow : l10n.enterCodeHowWide,
              style: muted,
            ),
            if (widget.listNearby) ...[
              const SizedBox(height: 12),
              if (state.joinable.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    state.discoveryFailed ? l10n.searchFailed : l10n.searching,
                  ),
                )
              else
                for (final device in state.joinable)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: NearbyCard(device: device, onPick: widget.onTarget),
                  ),
            ],
            const SizedBox(height: 16),
            if (widget.onScan case final onScan?) ...[
              FilledButton.tonalIcon(
                onPressed: onScan,
                icon: const Icon(Icons.qr_code_scanner, size: 20),
                label: Text(l10n.scanInstead),
              ),
              const SizedBox(height: 8),
            ],
            TextButton(
              onPressed: () => setState(() => _byAddress = true),
              child: Text(l10n.useAddress),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (target != null) ...[
          Text(
            l10n.typeDigitsFrom(target.name),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
        ],
        Text(
          target == null ? l10n.useAddressHow : l10n.openShowCode,
          style: muted,
        ),
        const SizedBox(height: 20),
        _DigitsForm(
          key: ValueKey(target?.fingerprint),
          state: state,
          target: target,
          onDone: () {
            _back();
            widget.onDone();
          },
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: _back, child: Text(l10n.chooseOther)),
      ],
    );
  }
}

class _DigitsForm extends StatefulWidget {
  const _DigitsForm({
    super.key,
    required this.state,
    required this.target,
    required this.onDone,
  });

  final AppState state;
  final NearbyDevice? target;
  final VoidCallback onDone;

  @override
  State<_DigitsForm> createState() => _DigitsFormState();
}

class _DigitsFormState extends State<_DigitsForm> {
  final _address = TextEditingController();
  final _digits = TextEditingController();
  final _addressFocus = FocusNode();
  final _digitsFocus = FocusNode();
  bool _busy = false;
  String? _addressError;
  String? _digitsError;
  String? _failure;

  @override
  void initState() {
    super.initState();
    // Autofocus gives way to the button that opened this form.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        (widget.target == null ? _addressFocus : _digitsFocus).requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _address.dispose();
    _digits.dispose();
    _addressFocus.dispose();
    _digitsFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l10n = L10n.of(context);
    final address = _address.text.trim();
    final digits = _digits.text;
    final addresses = widget.target?.addresses ?? [address];
    final addressOk = widget.target != null || isAddress(address);
    setState(() {
      _addressError = addressOk
          ? null
          : lacksPort(address)
          ? l10n.portMissing
          : l10n.ipAddressInvalid;
      _digitsError = digits.length == 6 ? null : l10n.digitsMissing;
      _failure = null;
    });
    if (!addressOk) return _addressFocus.requestFocus();
    if (digits.length != 6) return _digitsFocus.requestFocus();

    setState(() => _busy = true);
    String? failure;
    try {
      await widget.state.pairWithDigits(addresses, digits);
    } catch (e) {
      failure = errorText(e);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (failure == null) {
        _address.clear();
        _digits.clear();
        return;
      }
      if (isDigitsFailure(failure)) {
        _digits.clear();
        _digitsError = explainFailure(l10n, failure);
      } else {
        _failure = failure;
      }
    });
    if (failure == null) {
      widget.onDone();
    } else if (_digitsError != null) {
      _digitsFocus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.target == null) ...[
          TextField(
            controller: _address,
            focusNode: _addressFocus,
            readOnly: _busy,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: l10n.ipAddress,
              helperText: l10n.ipAddressHint,
              helperMaxLines: 3,
              errorText: _addressError,
            ),
          ),
          const SizedBox(height: 16),
        ],
        TextField(
          controller: _digits,
          focusNode: _digitsFocus,
          readOnly: _busy,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.go,
          autofillHints: const [AutofillHints.oneTimeCode],
          // Drops the space of a typed or pasted "123 456".
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          style: text.headlineSmall?.copyWith(letterSpacing: 6),
          decoration: InputDecoration(
            labelText: l10n.sixDigits,
            errorText: _digitsError,
          ),
          onChanged: (digits) {
            if (digits.length == 6) _submit();
          },
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? l10n.pairing : l10n.pair),
        ),
        if (_failure case final failure?)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Failure(failure),
          ),
      ],
    );
  }
}

class ShowCodePage extends StatefulWidget {
  const ShowCodePage({super.key, required this.state});

  final AppState state;

  @override
  State<ShowCodePage> createState() => _ShowCodePageState();
}

class _ShowCodePageState extends State<ShowCodePage> {
  static const _screen = MethodChannel('zero_link/screen');

  @override
  void initState() {
    super.initState();
    _keepScreenOn(true);
  }

  @override
  void dispose() {
    _keepScreenOn(false);
    super.dispose();
  }

  /// A phone that goes to sleep stops answering, and its code with it.
  void _keepScreenOn(bool on) {
    if (widget.state.isMobile) {
      _screen.invokeMethod<void>('keepOn', on).ignore();
    }
  }

  @override
  Widget build(BuildContext context) => PanelPage(
    title: L10n.of(context).showCode,
    child: ShowCode(state: widget.state),
  );
}

class EnterCodePage extends StatefulWidget {
  const EnterCodePage({super.key, required this.state, this.target});

  final AppState state;
  final NearbyDevice? target;

  @override
  State<EnterCodePage> createState() => _EnterCodePageState();
}

class _EnterCodePageState extends State<EnterCodePage> {
  late NearbyDevice? _target = widget.target;

  @override
  Widget build(BuildContext context) => PanelPage(
    title: L10n.of(context).enterCode,
    child: EnterCode(
      state: widget.state,
      target: _target,
      onTarget: (device) => setState(() => _target = device),
      onDone: () => Navigator.of(context).pop(),
      onScan: !widget.state.isMobile
          ? null
          : () => Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => ScanPage(state: widget.state),
              ),
            ),
    ),
  );
}

/// Asks before it pairs: any web page can open a link.
class PairLinkDialog extends StatefulWidget {
  const PairLinkDialog({super.key, required this.state, required this.link});

  final AppState state;
  final String link;

  @override
  State<PairLinkDialog> createState() => _PairLinkDialogState();
}

class _PairLinkDialogState extends State<PairLinkDialog> {
  bool _pairing = false;
  String? _error;

  Future<void> _pair() async {
    setState(() {
      _pairing = true;
      _error = null;
    });
    try {
      await widget.state.pair(widget.link);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _pairing = false;
        _error = errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return AlertDialog(
      title: Text(l10n.pairLink(pairingLinkName(widget.link))),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.pairLinkOnly),
          if (_error case final error?) ...[
            const SizedBox(height: 16),
            Failure(error),
          ],
        ],
      ),
      actions: [
        TextButton(
          autofocus: byKeyboard,
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        // The link can arrive before the app has started.
        ListenableBuilder(
          listenable: widget.state,
          builder: (context, _) => FilledButton(
            onPressed: _pairing || !widget.state.ready ? null : _pair,
            child: Text(_pairing ? l10n.pairing : l10n.pair),
          ),
        ),
      ],
    );
  }
}
