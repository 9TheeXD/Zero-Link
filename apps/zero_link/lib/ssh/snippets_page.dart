import 'package:material_ui/material_ui.dart';

import '../cards.dart';
import '../l10n/l10n.dart';
import '../palette.dart';
import '../theme.dart';
import '../widgets.dart';
import 'dialog_keys.dart';
import 'ssh.dart';
import 'terminal.dart';

class SnippetsPage extends StatelessWidget {
  const SnippetsPage({super.key, required this.ssh});

  final SshBackend ssh;

  void _edit(BuildContext context, [SshSnippet? snippet]) => showDialog<void>(
    context: context,
    // A tap beside it must not lose what was typed.
    barrierDismissible: false,
    builder: (_) => _Editor(ssh: ssh, snippet: snippet),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ssh,
    builder: (context, _) {
      final l10n = L10n.of(context);
      return PageBody(
        children: [
          Text(
            ssh.snippets.isEmpty ? l10n.snippetsEmpty : l10n.snippetsHow,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 16),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.tonalIcon(
              onPressed: () => _edit(context),
              icon: const Icon(Icons.add),
              label: Text(l10n.newSnippet),
            ),
          ),
          if (ssh.snippets.isNotEmpty)
            CardGrid(
              title: l10n.snippets,
              children: [
                for (final snippet in ssh.snippets)
                  SnippetCard(snippet, onTap: () => _edit(context, snippet)),
              ],
            ),
        ],
      );
    },
  );
}

class SnippetCard extends StatelessWidget {
  const SnippetCard(this.snippet, {super.key, required this.onTap});

  final SshSnippet snippet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => EntityCard(
    tile: const IconTile(Icons.code, TileColors.pink),
    title: snippet.name,
    line: snippet.text.trim().split('\n').first,
    onTap: onTap,
  );
}

/// Asks for a snippet and sends it to the terminal.
Future<void> pickSnippet(
  BuildContext context,
  SshBackend ssh,
  SshSession session,
) async {
  SshSnippet? picked;
  await showPalette(context, [
    for (final snippet in ssh.snippets)
      (
        icon: const IconTile(Icons.code, TileColors.pink, size: 28),
        title: snippet.name,
        detail: snippet.text.trim().split('\n').first,
        run: () => picked = snippet,
      ),
  ], hint: L10n.of(context).snippetTo(session.title));
  if (picked case final snippet? when context.mounted) {
    final live = LiveTerminal.of(session);
    await sendSnippet(context, live, snippet);
    live.focus.requestFocus();
  }
}

class _Editor extends StatefulWidget {
  const _Editor({required this.ssh, this.snippet});

  final SshBackend ssh;
  final SshSnippet? snippet;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final _was = widget.snippet;
  late final _name = TextEditingController(text: _was?.name);
  late final _text = TextEditingController(text: _was?.text);
  late bool _run = _was?.run ?? false;
  String? _textError, _failure;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = L10n.of(context);
    // Enter comes from the switch, not from an empty line at the end.
    final text = _text.text.trimRight();
    final empty = text.isEmpty;
    setState(() => _textError = empty ? l10n.snippetMissing : null);
    if (empty) return;
    final name = _name.text.trim();
    await _do(
      () => widget.ssh.saveSnippet(
        SshSnippet(
          id: _was?.id ?? '',
          name: name.isEmpty ? text.trim().split('\n').first : name,
          text: text,
          run: _run,
        ),
      ),
    );
  }

  Future<void> _delete() async {
    final l10n = L10n.of(context);
    final sure = await confirmDelete(
      context,
      l10n.deleteTitle(_was!.name),
      l10n.deleteSnippetBody,
    );
    if (sure) await _do(() => widget.ssh.deleteSnippet(_was));
  }

  Future<void> _do(Future<void> Function() change) async {
    setState(() {
      _saving = true;
      _failure = null;
    });
    try {
      await change();
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failure = L10n.of(context).saveFailed;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return DialogKeys(
      autofocus: _was != null,
      onEnter: _saving ? null : _save,
      child: AlertDialog(
        title: Text(_was == null ? l10n.newSnippet : l10n.editSnippet),
        scrollable: true,
        content: SizedBox(
          width: 480,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              TextField(
                controller: _text,
                autofocus: _was == null,
                autocorrect: false,
                enableSuggestions: false,
                smartDashesType: SmartDashesType.disabled,
                smartQuotesType: SmartQuotesType.disabled,
                minLines: 3,
                maxLines: 10,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(fontFamily: 'Zero Link Mono'),
                decoration: InputDecoration(
                  labelText: l10n.snippetText,
                  alignLabelWithHint: true,
                  errorText: _textError,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _name,
                onSubmitted: (_) => _saving ? null : _save(),
                decoration: InputDecoration(labelText: l10n.nameOptional),
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _run,
                onChanged: (on) => setState(() => _run = on),
                title: Text(l10n.snippetRun),
                subtitle: Text(l10n.snippetRunHow),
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
                foregroundColor: Theme.of(context).colorScheme.error,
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
