import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'l10n/l10n.dart';
import 'src/rust/api/guard.dart';
import 'widgets.dart';

/// Those that may view and control this PC now.
Iterable<Peer> _controlling(AppState state) =>
    state.peers.where((peer) => peer.granted.view && peer.granted.control);

/// Lets every device that controls this PC use its protected screens too. Windows asks for administrator
/// rights, and the service itself then asks about these devices.
Future<void> turnOnGuard(AppState state, L10n l10n) async {
  if (!(await guardState()).possible) throw l10n.guardPlace;
  if (_controlling(state).isEmpty) throw l10n.guardNobody;
  if (!await setGuard(wanted: true)) throw l10n.guardNotChanged;
}

/// The switch for the Windows service that shows and uses protected screens.
class GuardSetting extends StatefulWidget {
  const GuardSetting(this.state, {super.key});

  final AppState state;

  @override
  State<GuardSetting> createState() => _GuardSettingState();
}

class _GuardSettingState extends State<GuardSetting> {
  /// Null until it is known.
  GuardState? _now;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _run(() async {});
  }

  Future<void> _run(Future<void> Function() change) async {
    _busy = true;
    _error = null;
    try {
      await change();
    } catch (e) {
      _error = errorText(e);
    }
    try {
      _now = await guardState();
    } catch (e) {
      _error ??= errorText(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  void _set(bool on) {
    final l10n = L10n.of(context);
    setState(() {
      _run(() async {
        if (on) return turnOnGuard(widget.state, l10n);
        if (!await setGuard(wanted: false)) throw l10n.guardNotChanged;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final small = Theme.of(context).textTheme.bodySmall;
    final now = _now;
    final on = now?.installed ?? false;
    final possible = now?.possible ?? true;
    final devices = _controlling(widget.state);
    String names(Iterable<Peer> peers) => peers.map((p) => p.name).join(', ');
    final may = widget.state.peers.where(
      (peer) => now?.devices.contains(peer.fingerprint) ?? false,
    );
    final missing = devices.where(
      (peer) => !(now?.devices.contains(peer.fingerprint) ?? false),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.guardHow, style: small),
          value: on,
          onChanged: _busy || now == null || !on && !possible ? null : _set,
        ),
        if (!possible)
          Text(l10n.guardPlace, style: small)
        else if (!on && devices.isEmpty)
          Text(l10n.guardNobody, style: small),
        if (on)
          Text(
            may.isEmpty ? l10n.guardNobody : l10n.guardMay(names(may)),
            style: small,
          ),
        if (on && missing.isNotEmpty) ...[
          const SizedBox(height: 8),
          FilledButton.tonal(
            onPressed: _busy ? null : () => _set(true),
            child: Text(l10n.guardAlso(names(missing))),
          ),
        ],
        if (_error case final error?) ErrorLine(error),
      ],
    );
  }
}
