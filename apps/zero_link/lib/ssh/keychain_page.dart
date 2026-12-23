import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart' show errorText;
import '../cards.dart';
import '../l10n/l10n.dart';
import '../theme.dart';
import '../widgets.dart';
import 'session_state.dart';
import 'ssh.dart';

class KeychainPage extends StatelessWidget {
  const KeychainPage({super.key, required this.ssh});

  final SshBackend ssh;

  Future<void> _add(BuildContext context, {required bool import}) async {
    final key = await showDialog<SshKey>(
      context: context,
      // A tap beside it must not lose what was typed.
      barrierDismissible: false,
      builder: (_) => _AddKey(ssh, import: import),
    );
    if (key != null && context.mounted) _show(context, key);
  }

  void _show(BuildContext context, SshKey key) =>
      showDialog<void>(context: context, builder: (_) => _KeyDetails(ssh, key));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ssh,
    builder: (context, _) {
      final l10n = L10n.of(context);
      return PageBody(
        children: [
          Text(l10n.keychainHow, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => _add(context, import: false),
                icon: const Icon(Icons.add),
                label: Text(l10n.newKey),
              ),
              FilledButton.tonalIcon(
                onPressed: () => _add(context, import: true),
                icon: const Icon(Icons.file_open_outlined),
                label: Text(l10n.importKey),
              ),
            ],
          ),
          CardGrid(
            title: l10n.keys,
            children: [
              for (final key in [?ssh.deviceKey, ...ssh.keys])
                EntityCard(
                  tile: IconTile(
                    Icons.key,
                    key == ssh.deviceKey ? TileColors.teal : TileColors.slate,
                  ),
                  title: _name(l10n, ssh, key),
                  line: '${key.kind} · ${key.fingerprint}',
                  onTap: () => _show(context, key),
                  trailing: CopyButton(
                    key.publicLine,
                    label: l10n.copyPublicKey,
                  ),
                ),
            ],
          ),
          if (ssh.deviceKey == null) ...[
            const SizedBox(height: 16),
            ErrorLine(l10n.keyThisDeviceBroken),
          ],
        ],
      );
    },
  );
}

String _name(L10n l10n, SshBackend ssh, SshKey key) =>
    key == ssh.deviceKey ? l10n.keyThisDevice : key.name;

class _KeyDetails extends StatefulWidget {
  const _KeyDetails(this.ssh, this.shown);

  final SshBackend ssh;
  final SshKey shown;

  @override
  State<_KeyDetails> createState() => _KeyDetailsState();
}

class _KeyDetailsState extends State<_KeyDetails> {
  String? _failure;

  Future<void> _delete() async {
    final l10n = L10n.of(context);
    final users = widget.ssh.usersOf(widget.shown);
    final sure = await confirmDelete(
      context,
      l10n.deleteTitle(widget.shown.name),
      [
        if (users.isNotEmpty) l10n.keyUsedBy(users.join(', ')),
        l10n.deleteKeyBody,
      ].join('\n\n'),
    );
    if (!sure) return;
    try {
      await widget.ssh.deleteKey(widget.shown);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => _failure = l10n.saveFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final mono = text.bodySmall?.copyWith(fontFamily: 'Zero Link Mono');
    final key = widget.shown;
    final users = widget.ssh.usersOf(key);
    return AlertDialog(
      title: Text(_name(l10n, widget.ssh, key)),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.fingerprint, style: text.titleSmall),
            const SizedBox(height: 4),
            SelectableText('${key.kind} ${key.fingerprint}', style: mono),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: Text(l10n.publicKey, style: text.titleSmall)),
                CopyButton(key.publicLine, label: l10n.copyPublicKey),
              ],
            ),
            SelectableText(key.publicLine, style: mono),
            const SizedBox(height: 8),
            Text(l10n.publicKeyHow, style: text.bodySmall),
            if (users.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(l10n.keyUsedBy(users.join(', '))),
            ],
            if (_failure case final failure?) ErrorLine(failure),
          ],
        ),
      ),
      actions: [
        if (key != widget.ssh.deviceKey)
          TextButton(
            onPressed: _delete,
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: Text(l10n.delete),
          ),
        TextButton(
          autofocus: byKeyboard,
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.close),
        ),
      ],
    );
  }
}

class _AddKey extends StatefulWidget {
  const _AddKey(this.ssh, {required this.import});

  final SshBackend ssh;
  final bool import;

  @override
  State<_AddKey> createState() => _AddKeyState();
}

class _AddKeyState extends State<_AddKey> {
  final _name = TextEditingController();
  final _pasted = TextEditingController();
  final _passphrase = TextEditingController();

  /// From a file. Its text is never put on the screen.
  ({String name, String text})? _file;
  String? _nameError, _keyError, _passphraseError, _failure;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _pasted.dispose();
    _passphrase.dispose();
    super.dispose();
  }

  Future<void> _choose() async {
    final l10n = L10n.of(context);
    try {
      final file = await openFile();
      if (file == null || !mounted) return;
      // No private key is this long, and a wrong pick could be a film.
      final text = await file.length() > 1 << 16
          ? ''
          : utf8.decode(await file.readAsBytes(), allowMalformed: true);
      if (!mounted) return;
      setState(() {
        _file = (name: file.name, text: text);
        _keyError = text.isEmpty ? l10n.sshBadKey : null;
        if (_name.text.isEmpty) _name.text = file.name;
      });
    } catch (_) {
      if (mounted) setState(() => _keyError = l10n.filesHere);
    }
  }

  Future<void> _save() async {
    final l10n = L10n.of(context);
    final name = _name.text.trim();
    final pem = _file?.text ?? _pasted.text;
    setState(() {
      _nameError = name.isEmpty ? l10n.nameMissing : null;
      _keyError = widget.import && pem.trim().isEmpty ? l10n.keyMissing : null;
      _passphraseError = _failure = null;
    });
    if (_saving || _nameError != null || _keyError != null) return;
    setState(() => _saving = true);
    try {
      final key = widget.import
          ? await widget.ssh.importKey(
              name,
              pem,
              passphrase: _passphrase.text.isEmpty ? null : _passphrase.text,
            )
          : await widget.ssh.createKey(name);
      if (mounted) Navigator.pop(context, key);
    } catch (e) {
      if (!mounted) return;
      final why = explainSshFailure(l10n, errorText(e));
      setState(() {
        _saving = false;
        if (why == l10n.sshKeyLocked || why == l10n.sshBadPassphrase) {
          _passphraseError = why;
        } else if (why == l10n.sshBadKey) {
          _keyError = why;
        } else {
          _failure = why;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    const gap = SizedBox(height: 14);
    return FormKeys(
      onSubmit: _save,
      child: AlertDialog(
        title: Text(widget.import ? l10n.importKey : l10n.newKey),
        scrollable: true,
        content: SizedBox(
          width: 480,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.import ? l10n.importKeyHow : l10n.newKeyHow),
              const SizedBox(height: 20),
              TextField(
                controller: _name,
                autofocus: !widget.import,
                textInputAction: widget.import
                    ? TextInputAction.next
                    : TextInputAction.done,
                onEditingComplete: widget.import ? nextField : null,
                onSubmitted: widget.import ? null : (_) => _save(),
                decoration: InputDecoration(
                  labelText: l10n.name,
                  errorText: _nameError,
                ),
              ),
              if (widget.import) ...[
                gap,
                if (_file case final file?)
                  InputDecorator(
                    decoration: InputDecoration(
                      labelText: l10n.privateKey,
                      errorText: _keyError,
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => _file = null),
                        tooltip: l10n.removeFromList(file.name),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                    child: Text(file.name),
                  )
                else
                  TextField(
                    controller: _pasted,
                    autocorrect: false,
                    enableSuggestions: false,
                    smartDashesType: SmartDashesType.disabled,
                    minLines: 3,
                    maxLines: 5,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(fontFamily: 'Zero Link Mono'),
                    decoration: InputDecoration(
                      labelText: l10n.privateKeyPaste,
                      alignLabelWithHint: true,
                      errorText: _keyError,
                    ),
                  ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.tonalIcon(
                    onPressed: _choose,
                    icon: const Icon(Icons.file_open_outlined),
                    label: Text(l10n.chooseFile),
                  ),
                ),
                gap,
                TextField(
                  controller: _passphrase,
                  obscureText: true,
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    labelText: l10n.passphrase,
                    helperText: l10n.passphraseHow,
                    helperMaxLines: 3,
                    errorText: _passphraseError,
                  ),
                ),
              ],
              if (_failure case final failure?) ErrorLine(failure),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(widget.import ? l10n.import : l10n.create),
          ),
        ],
      ),
    );
  }
}
