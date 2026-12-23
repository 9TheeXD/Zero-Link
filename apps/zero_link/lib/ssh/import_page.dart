import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart' show errorText;
import '../l10n/l10n.dart';
import '../widgets.dart';
import 'session_state.dart';
import 'ssh.dart';

/// Shows what an ssh_config file holds before anything of it is saved.
class ImportPage extends StatefulWidget {
  const ImportPage({super.key, required this.ssh});

  final SshBackend ssh;

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  SshConfig? _found;
  final _chosen = <String>{};
  bool _withKeys = false, _busy = false;
  String? _failure;
  List<({String file, String error})>? _notCopied;

  @override
  void initState() {
    super.initState();
    // Phones have no such file of their own.
    if (!const {
      TargetPlatform.android,
      TargetPlatform.iOS,
    }.contains(defaultTargetPlatform)) {
      _read();
    }
  }

  Future<void> _read([String? path]) async {
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      final found = await widget.ssh.readConfig(path);
      if (!mounted) return;
      setState(() {
        _found = found;
        _withKeys = false;
        _chosen
          ..clear()
          ..addAll([
            for (final f in found.hosts)
              if (!_saved(f)) f.host.id,
          ]);
      });
    } catch (e) {
      _fail(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  void _fail(Object e) {
    if (!mounted) return;
    setState(
      () => _failure = explainSshFailure(L10n.of(context), errorText(e)),
    );
  }

  Future<void> _choose() async {
    try {
      final file = await openFile();
      if (file != null && mounted) await _read(file.path);
    } catch (e) {
      _fail(e);
    }
  }

  bool _saved(SshFound found) => widget.ssh.hosts.any(
    (h) =>
        h.name == found.host.name &&
        h.addresses.contains(found.host.addresses.first),
  );

  /// The chosen ones, and those they are reached through.
  Set<String> get _needed {
    final all = {for (final f in _found!.hosts) f.host.id: f};
    final needed = <String>{};
    void need(String id) {
      final found = all[id];
      if (found == null || !needed.add(id)) return;
      for (final jump in found.host.settings.jumps ?? const <String>[]) {
        if (all[jump] case final next? when !_saved(next)) need(jump);
      }
    }

    _chosen.forEach(need);
    return needed;
  }

  Future<void> _import(List<SshFound> hosts) async {
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      final left = await widget.ssh.importHosts(hosts, withKeys: _withKeys);
      if (!mounted) return;
      if (left.isEmpty) {
        Navigator.pop(context);
      } else {
        setState(() => _notCopied = left);
      }
    } catch (e) {
      _fail(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final found = _found;
    return PanelPage(
      title: l10n.importHosts,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_failure case final failure?) ErrorLine(failure),
          if (_notCopied case final left?)
            ..._result(context, left)
          else ...[
            Text(
              found == null
                  ? l10n.importHostsHow
                  : found.hosts.isEmpty
                  ? l10n.importNone(found.path)
                  : l10n.importFound(found.hosts.length, found.path),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                onPressed: _busy ? null : _choose,
                icon: const Icon(Icons.file_open_outlined),
                label: Text(
                  found == null ? l10n.chooseFile : l10n.chooseOtherFile,
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (found != null) ..._preview(context, found),
          ],
        ],
      ),
    );
  }

  List<Widget> _preview(BuildContext context, SshConfig found) {
    final l10n = L10n.of(context);
    final needed = _needed;
    final hosts = [
      for (final f in found.hosts)
        if (needed.contains(f.host.id)) f,
    ];
    final keys = {for (final f in hosts) ...f.keyFiles};
    return [
      for (final f in found.hosts)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: needed.contains(f.host.id),
          // One that others are reached through comes with them.
          onChanged: needed.contains(f.host.id) && !_chosen.contains(f.host.id)
              ? null
              : (on) => setState(
                  () =>
                      on! ? _chosen.add(f.host.id) : _chosen.remove(f.host.id),
                ),
          title: Text(f.host.name),
          subtitle: Text(
            [
              SshTarget(
                user: f.host.settings.user,
                address: f.host.addresses.first,
              ).name,
              if (f.host.settings.jumps case final jumps?)
                l10n.importThrough(jumps.join(', ')),
              if (_saved(f)) l10n.importSaved,
              if (needed.contains(f.host.id) && !_chosen.contains(f.host.id))
                l10n.importNeeded,
            ].join(' · '),
          ),
        ),
      if (keys.isNotEmpty) ...[
        const Divider(height: 24),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _withKeys,
          onChanged: (on) => setState(() => _withKeys = on!),
          title: Text(l10n.importKeys(keys.length)),
          subtitle: Text('${l10n.importKeysHow}\n${keys.join('\n')}'),
        ),
      ],
      if (found.leftOut.isNotEmpty) ...[
        const Divider(height: 24),
        Text(
          l10n.importLeftOut(found.leftOut.length),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        for (final why in SshLeftOut.values)
          if (found.leftOut.where((l) => l.why == why).toList() case final lines
              when lines.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(switch (why) {
              SshLeftOut.match => l10n.leftOutMatch,
              SshLeftOut.include => l10n.leftOutInclude,
              SshLeftOut.unsupported => l10n.leftOutUnsupported,
            }),
            const SizedBox(height: 4),
            SelectableText(
              [for (final l in lines) '${l.file}:${l.line}  ${l.text}']
                  .join('\n'),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(fontFamily: 'Zero Link Mono'),
            ),
          ],
      ],
      if (found.hosts.isNotEmpty) ...[
        const SizedBox(height: 24),
        FilledButton(
          autofocus: byKeyboard,
          onPressed: _busy || hosts.isEmpty ? null : () => _import(hosts),
          child: Text(l10n.importCount(hosts.length)),
        ),
      ],
    ];
  }

  List<Widget> _result(
    BuildContext context,
    List<({String file, String error})> left,
  ) {
    final l10n = L10n.of(context);
    return [
      Text(l10n.importedWithout),
      for (final (:file, :error) in left)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text('$file\n${explainSshFailure(l10n, error)}'),
        ),
      const SizedBox(height: 24),
      FilledButton(
        autofocus: byKeyboard,
        onPressed: () => Navigator.pop(context),
        child: Text(l10n.close),
      ),
    ];
  }
}
