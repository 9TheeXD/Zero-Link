import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'l10n/l10n.dart';
import 'pairing.dart';
import 'scan_page.dart';
import 'widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.state});

  final AppState state;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  /// Which half of the wide layout's pairing panel is open.
  bool _entering = false;
  NearbyDevice? _target;

  void _push(Widget page) =>
      Navigator.of(context)
        ..push(MaterialPageRoute<void>(builder: (_) => page));

  void _openScanner() => _push(ScanPage(state: widget.state));

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final l10n = L10n.of(context);
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 840;
          return AppPage(
            state: state,
            side: !wide ? null : _panel(l10n),
            bottom: wide
                ? null
                : Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _push(ShowCodePage(state: state)),
                          child: Text(l10n.showCode),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => state.isMobile
                              ? _openScanner()
                              : _push(EnterCodePage(state: state)),
                          child: Text(
                            state.isMobile ? l10n.scanCode : l10n.enterCode,
                          ),
                        ),
                      ),
                    ],
                  ),
            child: _Devices(
              state: state,
              onPick: (device) => wide
                  ? setState(() {
                      _entering = true;
                      _target = device;
                    })
                  : _push(EnterCodePage(state: state, target: device)),
            ),
          );
        },
      ),
    );
  }

  Widget _panel(L10n l10n) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.pairDevice, style: text.titleMedium),
        const SizedBox(height: 4),
        Text(
          l10n.onlyOneSide,
          style: text.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        SegmentedButton(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: false, label: Text(l10n.showCode)),
            ButtonSegment(value: true, label: Text(l10n.enterCode)),
          ],
          selected: {_entering},
          onSelectionChanged: (selected) => setState(() {
            _entering = selected.single;
            _target = null;
          }),
        ),
        const SizedBox(height: 20),
        if (_entering)
          EnterCode(
            state: widget.state,
            target: _target,
            onTarget: (device) => setState(() => _target = device),
            onDone: () {},
            onScan: widget.state.isMobile ? _openScanner : null,
            listNearby: false,
          )
        else
          ShowCode(state: widget.state),
      ],
    );
  }
}

class _Devices extends StatelessWidget {
  const _Devices({required this.state, required this.onPick});

  final AppState state;
  final ValueChanged<NearbyDevice> onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final muted = text.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final host = state.host!;
    final joinable = state.joinable;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.thisDevice, style: text.bodySmall),
        Text(state.deviceName, style: text.headlineSmall),
        const SizedBox(height: 4),
        if (host.addresses.isEmpty)
          Text(
            l10n.noNetwork,
            style: text.bodyMedium?.copyWith(color: theme.colorScheme.error),
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.addressLabel, style: muted),
              const SizedBox(width: 8),
              Expanded(child: Addresses(host)),
            ],
          ),
        const SizedBox(height: 32),
        Text(l10n.pairedDevices, style: text.titleMedium),
        const SizedBox(height: 8),
        const Divider(),
        if (state.peers.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(l10n.emptyHow, style: text.bodyLarge),
          ),
        for (final peer in state.peers) ...[
          PeerRow(state: state, peer: peer),
          const Divider(),
        ],
        const SizedBox(height: 32),
        Text(l10n.foundNearby, style: text.titleMedium),
        const SizedBox(height: 8),
        const Divider(),
        if (joinable.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              state.discoveryFailed
                  ? l10n.searchFailed
                  : state.peers.isEmpty
                  ? l10n.searching
                  : l10n.searchNone,
              style: muted,
            ),
          )
        else
          NearbyList(devices: joinable, onPick: onPick),
      ],
    );
  }
}
