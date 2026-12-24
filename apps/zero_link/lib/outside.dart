import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'l10n/l10n.dart';
import 'src/rust/api/link.dart' show OutsideState;

/// How it stands with links from the internet, and what helps where they do not work.
String outsideLine(L10n l10n, OutsideState state) => switch (state) {
  OutsideState.off => '',
  OutsideState.looking => l10n.outsideLooking,
  OutsideState.open => l10n.outsideOpen,
  OutsideState.onlyIpv6 => l10n.outsideOnlyIpv6,
  OutsideState.shared => l10n.outsideShared,
  OutsideState.closed => l10n.outsideClosed,
};

/// Whether paired devices may link to this one from other networks.
class OutsideSetting extends StatelessWidget {
  const OutsideSetting(this.state, {super.key});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final line = outsideLine(l10n, state.outsideState);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.outsideHow, style: text.bodySmall),
          value: state.outside,
          onChanged: state.setOutside,
        ),
        if (line.isNotEmpty)
          Semantics(
            liveRegion: true,
            child: Text(line, style: text.bodyMedium),
          ),
        if (state.outsideFirewallDiffers) ...[
          const SizedBox(height: 10),
          Text(
            state.outside ? l10n.outsideFirewall : l10n.outsideFirewallLeft,
            style: text.bodyMedium,
          ),
          const SizedBox(height: 10),
          FilledButton.tonal(
            onPressed: state.fixOutsideFirewall,
            child: Text(l10n.outsideFirewallFix),
          ),
        ],
      ],
    );
  }
}
