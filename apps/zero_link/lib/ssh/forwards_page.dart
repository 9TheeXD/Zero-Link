import 'package:material_ui/material_ui.dart';

import '../cards.dart';
import '../l10n/l10n.dart';
import '../theme.dart';
import '../widgets.dart';
import 'session_state.dart';
import 'ssh.dart';

class ForwardsPage extends StatelessWidget {
  const ForwardsPage({super.key, required this.ssh, required this.devices});

  final SshBackend ssh;

  /// Linked devices that allow it now.
  final List<SshDevice> devices;

  void _edit(BuildContext context, [SshForward? forward]) => showDialog<void>(
    context: context,
    // A tap beside it must not lose what was typed.
    barrierDismissible: false,
    builder: (_) => _Editor(ssh: ssh, devices: devices, forward: forward),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ssh,
    builder: (context, _) {
      final l10n = L10n.of(context);
      final possible = ssh.hosts.isNotEmpty || devices.isNotEmpty;
      return PageBody(
        children: [
          if (ssh.forwards.isEmpty) ...[
            Text(
              possible ? l10n.forwardingEmpty : l10n.forwardingNoHost,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
          ],
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.tonalIcon(
              onPressed: possible ? () => _edit(context) : null,
              icon: const Icon(Icons.add),
              label: Text(l10n.newForward),
            ),
          ),
          if (ssh.forwards.isNotEmpty)
            CardGrid(
              title: l10n.forwards,
              children: [
                for (final forward in ssh.forwards)
                  _ForwardCard(
                    key: ValueKey(forward.id),
                    ssh: ssh,
                    forward: forward,
                    through: _place(ssh, devices, forward.through),
                    tunnel: ssh.tunnels
                        .where((t) => t.forward.id == forward.id)
                        .firstOrNull,
                    onEdit: () => _edit(context, forward),
                  ),
              ],
            ),
        ],
      );
    },
  );
}

SshPlace? _place(SshBackend ssh, List<SshDevice> devices, String id) =>
    ssh.host(id) ?? devices.where((d) => d.fingerprint == id).firstOrNull;

/// What it does, in one line.
String _describe(L10n l10n, SshForward forward, String place) {
  final to = switch (forward.to) {
    null => '',
    final to => formatAddress(to, always: true),
  };
  return switch (forward.kind) {
    SshForwardKind.local => l10n.forwardLocal(to, place),
    SshForwardKind.dynamic => l10n.forwardDynamic(place),
    SshForwardKind.remote => l10n.forwardRemote(to, place),
  };
}

class _ForwardCard extends StatefulWidget {
  const _ForwardCard({
    super.key,
    required this.ssh,
    required this.forward,
    required this.through,
    required this.tunnel,
    required this.onEdit,
  });

  final SshBackend ssh;
  final SshForward forward;

  /// Null when its host was deleted, or its device is not linked now.
  final SshPlace? through;
  final SshTunnel? tunnel;
  final VoidCallback onEdit;

  @override
  State<_ForwardCard> createState() => _ForwardCardState();
}

class _ForwardCardState extends State<_ForwardCard> {
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    _watch(null, widget.tunnel);
  }

  @override
  void didUpdateWidget(_ForwardCard old) {
    super.didUpdateWidget(old);
    if (old.tunnel != widget.tunnel) _watch(old.tunnel, widget.tunnel);
  }

  @override
  void dispose() {
    widget.tunnel?.removeListener(_onTunnel);
    super.dispose();
  }

  void _watch(SshTunnel? before, SshTunnel? now) {
    before?.removeListener(_onTunnel);
    now?.addListener(_onTunnel);
    if (now != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _onTunnel());
    }
  }

  static bool _asks(SshLink link) =>
      link.state is SshAskTrust || link.state is SshAskLogin;

  /// A server's question comes up by itself, as there is no page to put it on.
  Future<void> _onTunnel() async {
    final tunnel = widget.tunnel;
    if (!mounted || _asking || tunnel == null || !_asks(tunnel)) return;
    _asking = true;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _Question(tunnel, onGiveUp: () => widget.ssh.close(tunnel)),
    );
    _asking = false;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.tunnel]),
    builder: (context, _) {
      final l10n = L10n.of(context);
      final colors = Theme.of(context).colorScheme;
      final forward = widget.forward;
      final through = widget.through;
      final tunnel = widget.tunnel;
      final what = _describe(l10n, forward, through?.name ?? l10n.forwardGone);
      final failed = tunnel?.portError != null || tunnel?.state is SshEnded;
      final open = tunnel?.state is SshConnected ? tunnel!.port : null;
      return EntityCard(
        tile: const IconTile(Icons.swap_horiz, TileColors.orange),
        title: forward.name.isEmpty ? what : forward.name,
        line: switch (tunnel) {
          null when through == null => l10n.forwardNotNow,
          null => forward.name.isEmpty ? l10n.off : what,
          SshTunnel(:final portError?) => explainSshFailure(l10n, portError),
          SshTunnel(state: SshEnded(:final error?)) => explainSshFailure(
            l10n,
            error,
          ),
          _ when open != null =>
            forward.kind == SshForwardKind.remote
                ? l10n.forwardOpenThere(through?.name ?? '', '127.0.0.1:$open')
                : forward.port != 0 && forward.port != open
                ? l10n.forwardMoved('127.0.0.1:$open', '${forward.port}')
                : l10n.forwardOpen('127.0.0.1:$open'),
          SshTunnel(:final state) => sessionStatus(l10n, state),
        },
        lineColor: failed
            ? colors.error
            : open != null
            ? colors.primary
            : null,
        onTap: widget.onEdit,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (open != null && forward.kind != SshForwardKind.remote)
              CopyButton('127.0.0.1:$open', label: l10n.copyAddress),
            Semantics(
              label: forward.name.isEmpty ? what : forward.name,
              child: Switch(
                value: tunnel != null,
                onChanged: tunnel == null && through == null
                    ? null
                    : (on) => on
                          ? widget.ssh.start(forward, through!)
                          : widget.ssh.close(tunnel!),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Stays while the server asks, and closes itself after that.
class _Question extends StatefulWidget {
  const _Question(this.tunnel, {required this.onGiveUp});

  final SshTunnel tunnel;
  final VoidCallback onGiveUp;

  @override
  State<_Question> createState() => _QuestionState();
}

class _QuestionState extends State<_Question> {
  @override
  void initState() {
    super.initState();
    widget.tunnel.addListener(_onTunnel);
  }

  @override
  void dispose() {
    widget.tunnel.removeListener(_onTunnel);
    super.dispose();
  }

  void _onTunnel() => _ForwardCardState._asks(widget.tunnel)
      ? setState(() {})
      : Navigator.pop(context);

  @override
  Widget build(BuildContext context) => Dialog(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: SessionQuestion(
        session: widget.tunnel,
        onClose: widget.onGiveUp,
        inDialog: true,
      ),
    ),
  );
}

class _Editor extends StatefulWidget {
  const _Editor({required this.ssh, required this.devices, this.forward});

  final SshBackend ssh;
  final List<SshDevice> devices;
  final SshForward? forward;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final _was = widget.forward;
  late final _name = TextEditingController(text: _was?.name);
  late final _to = TextEditingController(
    text: switch (_was?.to) {
      null => null,
      final to => formatAddress(to, always: true),
    },
  );
  late final _port = TextEditingController(
    text: (_was?.port ?? 0) == 0 ? null : '${_was!.port}',
  );
  late SshForwardKind _kind = _was?.kind ?? SshForwardKind.local;
  late String? _through = _was?.through;
  String? _toError, _portError, _throughError, _failure;
  bool _saving = false;

  /// Linked devices don't open ports for others.
  List<SshPlace> get _places => [
    if (_kind != SshForwardKind.remote) ...widget.devices,
    ...widget.ssh.hosts,
  ];

  static String _id(SshPlace place) => switch (place) {
    SshHost(:final id) => id,
    SshDevice(:final fingerprint) => fingerprint,
    SshTarget(:final name) => name,
  };

  @override
  void dispose() {
    _name.dispose();
    _to.dispose();
    _port.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = L10n.of(context);
    final dynamic = _kind == SshForwardKind.dynamic;
    final to = dynamic ? null : parseSshAddress(_to.text.trim(), port: null);
    final port = _port.text.trim().isEmpty
        ? 0
        : int.tryParse(_port.text.trim());
    final place = _places.where((p) => _id(p) == _through).firstOrNull;
    setState(() {
      _throughError = place == null ? l10n.forwardThroughMissing : null;
      _toError = dynamic || to != null
          ? place is SshDevice &&
                    to != null &&
                    !const {'localhost', '127.0.0.1', '::1'}.contains(to.host)
                ? l10n.forwardDeviceOnly
                : null
          : l10n.forwardToInvalid;
      _portError = port == null || port < 0 || port > 65535
          ? l10n.portInvalid
          : null;
      _failure = null;
    });
    if (_saving || [_throughError, _toError, _portError].nonNulls.isNotEmpty) {
      return;
    }
    setState(() => _saving = true);
    try {
      final saved = await widget.ssh.saveForward(
        SshForward(
          id: _was?.id ?? '',
          name: _name.text.trim(),
          through: _through!,
          kind: _kind,
          port: port!,
          to: to,
        ),
      );
      // One that is on goes on with what it is now.
      if (_running case final running?) {
        widget.ssh
          ..close(running)
          ..start(saved, place!);
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failure = l10n.saveFailed;
        });
      }
    }
  }

  SshTunnel? get _running =>
      widget.ssh.tunnels.where((t) => t.forward.id == _was?.id).firstOrNull;

  Future<void> _delete() async {
    final l10n = L10n.of(context);
    final sure = await confirmDelete(
      context,
      l10n.deleteForwardTitle,
      l10n.deleteForwardBody,
    );
    if (!sure) return;
    try {
      final running = _running;
      await widget.ssh.deleteForward(_was!);
      if (running != null) widget.ssh.close(running);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => _failure = l10n.saveFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    const gap = SizedBox(height: 14);
    final remote = _kind == SshForwardKind.remote;
    return FormKeys(
      child: AlertDialog(
        title: Text(_was == null ? l10n.newForward : l10n.editForward),
        scrollable: true,
        content: SizedBox(
          width: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              Choice<SshForwardKind>(
                label: l10n.forwardKind,
                value: _kind,
                helper: switch (_kind) {
                  SshForwardKind.local => l10n.forwardLocalHow,
                  SshForwardKind.dynamic => l10n.forwardDynamicHow,
                  SshForwardKind.remote => l10n.forwardRemoteHow,
                },
                options: {
                  SshForwardKind.local: l10n.forwardLocalKind,
                  SshForwardKind.dynamic: l10n.forwardDynamicKind,
                  SshForwardKind.remote: l10n.forwardRemoteKind,
                },
                onChanged: (kind) => setState(() => _kind = kind!),
              ),
              gap,
              Choice<String?>(
                key: ValueKey(remote),
                label: l10n.forwardThrough,
                value: _places.any((p) => _id(p) == _through) ? _through : null,
                error: _throughError,
                options: {
                  if (!_places.any((p) => _id(p) == _through))
                    null: l10n.choose,
                  for (final place in _places) _id(place): place.name,
                },
                onChanged: (id) => setState(() => _through = id),
              ),
              if (_kind != SshForwardKind.dynamic) ...[
                gap,
                TextField(
                  controller: _to,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: l10n.forwardTo,
                    helperText: remote
                        ? l10n.forwardToHere
                        : l10n.forwardToThere,
                    errorText: _toError,
                  ),
                ),
              ],
              gap,
              TextField(
                controller: _port,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: remote ? l10n.portThere : l10n.portHere,
                  helperText: remote ? l10n.portThereHow : l10n.portHereHow,
                  errorText: _portError,
                ),
              ),
              gap,
              TextField(
                controller: _name,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                decoration: InputDecoration(labelText: l10n.nameOptional),
              ),
              if (_failure case final failure?) ErrorLine(failure),
            ],
          ),
        ),
        actions: [
          if (_was != null)
            TextButton(
              onPressed: _saving ? null : _delete,
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
              ),
              child: Text(l10n.delete),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(l10n.save),
          ),
        ],
      ),
    );
  }
}
