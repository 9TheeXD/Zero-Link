import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'android.dart';
import 'app_state.dart';
import 'background.dart';
import 'camera/camera_page.dart';
import 'camera/cameras.dart' show usesCameras;
import 'cards.dart';
import 'deck/deck_page.dart';
import 'l10n/l10n.dart';
import 'notices.dart';
import 'pairing.dart';
import 'scan_page.dart';
import 'screen/iphone.dart';
import 'screen/view_page.dart';
import 'share_widgets.dart';
import 'src/rust/api/link.dart' show DeviceOs, LinkWay;
import 'system/computer_page.dart';
import 'widgets.dart';

/// What the devices section can show beside its cards, or on a page of its own on phones.
sealed class DevicePanel {}

class CodePanel extends DevicePanel {}

class EnterPanel extends DevicePanel {
  EnterPanel([this.target]);

  final NearbyDevice? target;
}

class PeerPanel extends DevicePanel {
  PeerPanel(this.peer);

  final Peer peer;
}

class DevicesPage extends StatelessWidget {
  const DevicesPage({
    super.key,
    required this.state,
    required this.onPanel,
    this.selected,
  });

  final AppState state;
  final ValueChanged<DevicePanel> onPanel;
  final Peer? selected;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final notices = [
      if (state.firewallStatus != FirewallStatus.ok)
        FirewallNotice(state: state),
      if (state.update case final update? when hasGitHub)
        UpdateNotice(state: state, release: update),
    ];
    if (!state.ready) {
      return PageBody(
        children: [
          ...notices,
          if (state.startError == null)
            Text(l10n.starting)
          else
            StartFailed(state: state),
        ],
      );
    }
    final host = state.host!;
    final joinable = state.joinable;
    return PageBody(
      children: [
        ...notices,
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 24,
          runSpacing: 12,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.thisDevice, style: text.bodySmall),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(state.deviceName, style: text.headlineSmall),
                    ),
                    IconButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => _RenameDialog(state),
                      ),
                      tooltip: l10n.renameDevice,
                      icon: const Icon(Icons.edit_outlined, size: 20),
                    ),
                  ],
                ),
                if (host.addresses.isEmpty)
                  Text(
                    l10n.noNetwork,
                    style: text.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  )
                else
                  Addresses(
                    host,
                    style: text.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => onPanel(CodePanel()),
                  icon: const Icon(Icons.qr_code_2),
                  label: Text(l10n.showCode),
                ),
                if (state.isMobile)
                  FilledButton.tonalIcon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ScanPage(state: state),
                      ),
                    ),
                    icon: const Icon(Icons.qr_code_scanner),
                    label: Text(l10n.scanCode),
                  )
                else
                  FilledButton.tonalIcon(
                    onPressed: () => onPanel(EnterPanel()),
                    icon: const Icon(Icons.dialpad),
                    label: Text(l10n.enterCode),
                  ),
              ],
            ),
          ],
        ),
        if (state.peers.isEmpty) ...[
          SectionTitle(l10n.pairedDevices),
          Text(l10n.emptyHow, style: text.bodyLarge),
        ] else
          CardGrid(
            title: l10n.pairedDevices,
            children: [
              for (final peer in state.peers)
                _PeerCard(
                  state: state,
                  peer: peer,
                  selected: peer == selected,
                  onTap: () => onPanel(PeerPanel(peer)),
                ),
            ],
          ),
        if (joinable.isEmpty) ...[
          SectionTitle(l10n.foundNearby),
          Text(
            state.discoveryFailed
                ? l10n.searchFailed
                : state.peers.isEmpty
                ? l10n.searching
                : l10n.searchNone,
            style: text.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ] else
          CardGrid(
            title: l10n.foundNearby,
            children: [
              for (final device in joinable)
                NearbyCard(
                  device: device,
                  onPick: (device) => onPanel(EnterPanel(device)),
                ),
            ],
          ),
      ],
    );
  }
}

String peerStatus(L10n l10n, AppState state, Peer peer) =>
    switch (peer.status) {
      PeerStatus.connected => connectedBy(l10n, peer),
      PeerStatus.connecting => l10n.connecting,
      _ when peer.connectError != null => l10n.connectFailed,
      _ when state.isNearby(peer) => l10n.nearby,
      _ => l10n.notConnected,
    };

/// That it is linked, and over what.
String connectedBy(L10n l10n, Peer peer) {
  final way = switch (peer.way) {
    LinkWay.cable => l10n.wayCable,
    LinkWay.network => l10n.wayNetwork,
    LinkWay.vpn => 'VPN',
    LinkWay.internet => l10n.wayInternet,
    null => null,
  };
  return [l10n.connected, ?way].join(' · ');
}

class _PeerCard extends StatelessWidget {
  const _PeerCard({
    required this.state,
    required this.peer,
    required this.selected,
    required this.onTap,
  });

  final AppState state;
  final Peer peer;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state.sharing,
    builder: (context, _) => _card(context),
  );

  Widget _card(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final connected = peer.status == PeerStatus.connected;
    final failed = peer.connectError != null;
    final micros = peer.rttMicros;
    return EntityCard(
      tile: deviceTile(peer.os, peer.kind),
      title: peer.name,
      line:
          transferLine(l10n, state.sharing.of(peer)) ??
          peerStatus(l10n, state, peer),
      lineColor: connected
          ? theme.colorScheme.primary
          : failed
          ? theme.colorScheme.error
          : null,
      selected: selected,
      onTap: onTap,
      trailing: connected
          ? peer.allowed.view
                ? FilledButton.tonal(
                    onPressed: () => ViewPage.open(context, state, peer),
                    child: Text(
                      l10n.viewScreen,
                      semanticsLabel: l10n.viewScreenOf(peer.name),
                    ),
                  )
                : micros == null
                ? null
                : Semantics(
                    label: l10n.roundTripSpoken(formatMillis(micros)),
                    excludeSemantics: true,
                    child: Text(
                      '${formatMillis(micros)} ms',
                      style: theme.textTheme.titleSmall,
                    ),
                  )
          : peer.dialable && peer.status == PeerStatus.disconnected
          ? FilledButton.tonal(
              onPressed: () => state.connect(peer),
              child: Text(
                l10n.connect,
                semanticsLabel: '${l10n.connect} ${peer.name}',
              ),
            )
          : null,
    );
  }
}

/// Everything about one paired device.
class PeerDetails extends StatelessWidget {
  const PeerDetails({
    super.key,
    required this.state,
    required this.peer,
    required this.onForgotten,
    this.onTerminal,
    this.onFiles,
  });

  final AppState state;
  final Peer peer;
  final VoidCallback onForgotten;

  /// Null without SSH. Shown only while the other side allows them.
  final VoidCallback? onTerminal, onFiles;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) => _content(context),
  );

  Widget _content(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final text = theme.textTheme;
    final connected = peer.status == PeerStatus.connected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            deviceTile(peer.os, peer.kind, size: 48),
            const SizedBox(width: 14),
            LinkGlyph(peer.status),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                switch (peer.status) {
                  PeerStatus.connected => connectedBy(l10n, peer),
                  PeerStatus.connecting => l10n.connecting,
                  _ when !peer.dialable => l10n.connectsToUs,
                  _ => state.isNearby(peer) ? l10n.nearby : l10n.notFound,
                },
                style: text.bodyMedium?.copyWith(
                  color: connected ? colors.primary : colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        if (connected) ...[
          const SizedBox(height: 16),
          RoundTrip(peer.rttMicros, align: CrossAxisAlignment.start),
        ],
        if (peer.connectError case final error?) ...[
          const SizedBox(height: 16),
          Failure(error),
        ],
        const SizedBox(height: 24),
        if (connected) ...[_viewScreen(context), const SizedBox(height: 8)],
        if (connected && peer.allowed.terminal && onTerminal != null) ...[
          FilledButton.tonalIcon(
            onPressed: onTerminal,
            icon: const Icon(Icons.terminal),
            label: Text(l10n.openTerminal),
          ),
          const SizedBox(height: 8),
        ],
        if (connected && peer.allowed.files && onFiles != null) ...[
          FilledButton.tonalIcon(
            onPressed: onFiles,
            icon: const Icon(Icons.folder_outlined),
            label: Text(l10n.openFiles),
          ),
          const SizedBox(height: 8),
        ],
        CameraSection(state: state, peer: peer),
        ComputerSection(state: state, peer: peer),
        NoticesButton(state: state, peer: peer),
        DeckSection(state: state, peer: peer),
        ShareSection(state: state, peer: peer),
        if (peer.dialable)
          connected
              ? FilledButton.tonal(
                  onPressed: () => state.disconnect(peer),
                  child: Text(l10n.disconnect),
                )
              : FilledButton(
                  onPressed: peer.status == PeerStatus.connecting
                      ? null
                      : () => state.connect(peer),
                  child: Text(l10n.connect),
                ),
        if (state.permissions.isNotEmpty) _permissions(context),
        const SizedBox(height: 16),
        TextButton(
          onPressed: () => _confirmForget(context),
          style: TextButton.styleFrom(foregroundColor: colors.error),
          child: Text(l10n.forget),
        ),
      ],
    );
  }

  Widget _viewScreen(BuildContext context) {
    final l10n = L10n.of(context);
    if (peer.allowed.view) {
      return FilledButton.icon(
        onPressed: () => ViewPage.open(context, state, peer),
        icon: const Icon(Icons.desktop_windows_outlined),
        label: Text(l10n.viewScreen),
      );
    }
    return Text(switch (peer.os) {
      DeviceOs.windows ||
      DeviceOs.linux ||
      DeviceOs.android ||
      DeviceOs.unknown => l10n.screenAllowHow(peer.name, l10n.viewTitle),
      // Before 0.3 it could not, and while it is away it does not tell.
      DeviceOs.ios when peer.minor == 0 || peer.minor >= 3 =>
        l10n.screenAllowHow(peer.name, l10n.viewTitle),
      _ => l10n.screenUnsupported(peer.name),
    }, style: Theme.of(context).textTheme.bodyMedium);
  }

  Widget _permissions(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final allowed = [
      for (final permission in Permission.values)
        if (peer.allowed.has(permission)) _may(l10n, permission),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(l10n.permissionsTitle(peer.name)),
        Text(l10n.permissionsHow, style: text.bodySmall),
        const SizedBox(height: 8),
        for (final permission in state.permissions)
          if (permission != Permission.camera || usesCameras(peer)) ...[
            _switch(context, l10n, permission),
            if (_isIos && permission == Permission.view && peer.granted.view)
              const ExtensionMissing(),
          ],
        if (_isAndroid && peer.granted.control) const ControlSetup(),
        // The one for control asks for the same app.
        if (_isAndroid &&
            peer.granted.clipboard &&
            (controllable || !peer.granted.control))
          const ClipboardSetup(),
        if (_isAndroid && peer.granted.notices) const NoticesSetup(),
        if (peer.status == PeerStatus.connected) ...[
          const SizedBox(height: 12),
          Text(
            allowed.isEmpty
                ? l10n.allowsNothing(peer.name)
                : l10n.allowsYou(peer.name, allowed.join(', ')),
            style: text.bodyMedium,
          ),
        ],
      ],
    );
  }

  static bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;
  static bool get _isIos => defaultTargetPlatform == TargetPlatform.iOS;

  Widget _switch(BuildContext context, L10n l10n, Permission permission) {
    final (title, what) = switch (permission) {
      Permission.view when _isAndroid => (l10n.viewTitle, l10n.viewWhatPhone),
      Permission.control when _isAndroid => (
        l10n.controlTitle,
        l10n.controlWhatPhone,
      ),
      Permission.view when _isIos => (l10n.viewTitle, l10n.viewWhatIos),
      Permission.control when _isIos => (
        l10n.controlTitle,
        l10n.controlWhatIos,
      ),
      Permission.view => (l10n.viewTitle, l10n.viewWhat),
      Permission.control => (l10n.controlTitle, l10n.controlWhat),
      Permission.terminal => (l10n.terminalTitle, l10n.terminalWhat),
      Permission.files => (l10n.filesTitle, l10n.filesWhat),
      Permission.forward => (l10n.forwardTitle, l10n.forwardWhat),
      Permission.clipboard when _isAndroid => (
        l10n.clipboardTitle,
        l10n.clipboardWhatAndroid,
      ),
      Permission.clipboard when _isIos => (
        l10n.clipboardTitleIos,
        l10n.clipboardWhatIos(l10n.sendClipboard),
      ),
      Permission.clipboard => (l10n.clipboardTitle, l10n.clipboardWhat),
      Permission.media => (l10n.mediaTitle, l10n.mediaWhat),
      Permission.system => (l10n.systemTitle, l10n.systemWhat),
      Permission.notices => (l10n.noticesTitle, l10n.noticesWhat),
      Permission.camera => (l10n.cameraTitle, l10n.cameraWhat),
    };
    final text = Theme.of(context).textTheme;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: text.titleSmall),
      subtitle: Text(what, style: text.bodySmall),
      value: peer.granted.has(permission),
      onChanged: (on) async {
        final messenger = ScaffoldMessenger.of(context);
        if (on && permission == Permission.view && _isAndroid) Background.ask();
        try {
          await state.setPermission(peer, permission, on);
        } catch (_) {
          messenger.showSnackBar(
            SnackBar(content: Text(l10n.permissionNotSaved)),
          );
        }
      },
    );
  }

  String _may(L10n l10n, Permission permission) => switch (permission) {
    Permission.view => l10n.mayView,
    Permission.control => l10n.mayControl,
    Permission.terminal => l10n.mayTerminal,
    Permission.files => l10n.mayFiles,
    Permission.forward => l10n.mayForward,
    Permission.clipboard => l10n.mayClipboard,
    Permission.media => l10n.mayMedia,
    Permission.system => l10n.maySystem,
    Permission.notices => l10n.mayNotices,
    Permission.camera => l10n.mayCamera,
  };

  Future<void> _confirmForget(BuildContext context) async {
    final l10n = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final sure = await confirmDelete(
      context,
      l10n.forgetTitle(peer.name),
      l10n.forgetBody,
      action: l10n.forget,
    );
    if (!sure) return;
    try {
      await state.forget(peer);
      onForgotten();
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.forgetFailed)));
    }
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog(this.state);

  final AppState state;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(text: widget.state.deviceName);
  String? _failure;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    try {
      await widget.state.rename(_name.text);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _failure = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return AlertDialog(
      title: Text(l10n.renameDevice),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: TextField(
          controller: _name,
          autofocus: true,
          maxLength: 60,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(
            helperText: l10n.renameDeviceHow,
            helperMaxLines: 3,
            errorText: _failure,
            errorMaxLines: 3,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _save, child: Text(l10n.save)),
      ],
    );
  }
}
