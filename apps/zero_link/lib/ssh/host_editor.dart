import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../widgets.dart';
import 'look_page.dart';
import 'ssh.dart';

String editorTitle(L10n l10n, Object entry) => switch (entry) {
  SshHost(id: '') => l10n.newHost,
  SshGroup(id: '') => l10n.newGroup,
  SshHost() => l10n.editHost,
  _ => l10n.editGroup,
};

/// Edits a host, or a group, whose settings the hosts in it take over.
class HostEditor extends StatefulWidget {
  const HostEditor({
    super.key,
    required this.ssh,
    required this.entry,
    required this.onOpen,
    required this.onDone,
  });

  final SshBackend ssh;

  /// An [SshHost] or an [SshGroup].
  final Object entry;
  final ValueChanged<SshHost> onOpen;
  final VoidCallback onDone;

  @override
  State<HostEditor> createState() => HostEditorState();
}

class HostEditorState extends State<HostEditor> {
  late final _host = widget.entry is SshHost ? widget.entry as SshHost : null;
  late final _own = widget.entry is SshGroup ? widget.entry as SshGroup : null;
  late final SshSettings _was = _host?.settings ?? _own!.settings;
  late final bool _isNew = (_host?.id ?? _own!.id).isEmpty;

  late final _addresses = [
    for (final address in _host?.addresses ?? const <SshAddress>[])
      TextEditingController(text: formatAddress(address)),
    if (_host?.addresses.isEmpty ?? false) TextEditingController(),
  ];
  late final _name = TextEditingController(text: _host?.name ?? _own?.name);
  late final _user = TextEditingController(text: _was.user);
  final _password = TextEditingController();
  late final _tags = TextEditingController(text: _host?.tags.join(', '));
  late final _startup = TextEditingController(text: _was.startup);
  late final _variables = TextEditingController(
    text: _was.variables?.entries.map((v) => '${v.key}=${v.value}').join('\n'),
  );
  late final _proxy = TextEditingController(
    text: switch (_was.proxy) {
      null => null,
      final proxy => formatAddress(proxy.address),
    },
  );

  late String? _group = _host?.group ?? _own?.parent;
  late String? _key = _was.key;
  late List<String> _jumps = [...?_was.jumps];
  late SshProxyKind? _proxyKind = _was.proxy?.kind;
  late SshKeeper? _keeper = _was.keeper;
  bool _forgetPassword = false;
  late bool _more =
      _was.jumps != null ||
      _was.proxy != null ||
      _was.startup != null ||
      _was.variables != null ||
      _was.keeper != null;

  /// By address field, and -1 for the proxy, -2 for the name, -3 for the variables.
  final _wrong = <int, String>{};
  String? _failure;
  bool _saving = false;

  List<TextEditingController> get _fields => [
    ..._addresses,
    _name,
    _user,
    _password,
    _tags,
    _startup,
    _variables,
    _proxy,
  ];

  String get _now => [
    for (final field in _fields) field.text,
    _group,
    _key,
    ..._jumps,
    _proxyKind,
    _keeper,
    _forgetPassword,
  ].join('\n');
  late final String _before;

  @override
  void initState() {
    super.initState();
    _before = _now;
  }

  /// Asks when something typed here would be lost.
  Future<bool> mayLeave() async {
    if (_now == _before) return true;
    final l10n = L10n.of(context);
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.discardTitle),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: Text(l10n.discard),
          ),
          FilledButton(
            autofocus: byKeyboard,
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.keepEditing),
          ),
        ],
      ),
    );
    return leave ?? false;
  }

  Future<void> _leave() async {
    if (await mayLeave() && mounted) widget.onDone();
  }

  @override
  void dispose() {
    for (final field in _fields) {
      field.dispose();
    }
    super.dispose();
  }

  String? _text(TextEditingController field) {
    final text = field.text.trim();
    return text.isEmpty ? null : text;
  }

  /// What the first button does.
  void _submit() => _save(open: _host != null);

  void _enter() {
    if (!nextField()) _submit();
  }

  TextInputAction _last(bool last) =>
      last && !_more ? TextInputAction.go : TextInputAction.next;

  Future<void> _save({bool open = false}) async {
    final l10n = L10n.of(context);
    _wrong.clear();
    final addresses = <SshAddress>[];
    for (final (i, field) in _addresses.indexed) {
      final text = _text(field);
      if (text == null && (i > 0 || _addresses.length > 1)) continue;
      final address = text == null ? null : parseSshAddress(text);
      if (address == null) {
        _wrong[i] = l10n.hostAddressInvalid;
      } else {
        addresses.add(address);
      }
    }
    if (_host != null && addresses.isEmpty && _wrong.isEmpty) {
      _wrong[0] = l10n.hostAddressInvalid;
    }
    final name = _text(_name);
    if (_own != null && name == null) _wrong[-2] = l10n.nameMissing;
    final proxyAt = _proxyKind == null
        ? null
        : parseSshAddress(_proxy.text.trim());
    if (_proxyKind != null && proxyAt == null) {
      _wrong[-1] = l10n.hostAddressInvalid;
      _more = true;
    }
    final variables = <String, String>{};
    for (final line in _variables.text.split('\n')) {
      if (line.trim().isEmpty) continue;
      final match = RegExp(r'^\s*([A-Za-z_][A-Za-z0-9_]*)=(.*)$')
          .firstMatch(line);
      if (match == null) {
        _wrong[-3] = l10n.variablesInvalid(line.trim());
        _more = true;
      } else {
        variables[match[1]!] = match[2]!;
      }
    }
    setState(() => _failure = null);
    if (_wrong.isNotEmpty || _saving) return;

    final settings = SshSettings(
      user: _text(_user),
      key: _key,
      hasPassword: _password.text.isNotEmpty || _keepsPassword,
      jumps: _jumps.isEmpty ? null : _jumps,
      proxy: proxyAt == null ? null : (kind: _proxyKind!, address: proxyAt),
      startup: _text(_startup),
      variables: variables.isEmpty ? null : variables,
      keeper: _keeper,
    );
    final password = _password.text.isNotEmpty
        ? _password.text
        : _forgetPassword
        ? ''
        : null;
    setState(() => _saving = true);
    try {
      if (_host case final host?) {
        final saved = await widget.ssh.saveHost(
          SshHost(
            id: host.id,
            name: name ?? addresses.first.host,
            addresses: addresses,
            group: _group,
            tags: {
              for (final tag in _tags.text.split(','))
                if (tag.trim().isNotEmpty) tag.trim(),
            }.toList(),
            os: host.os,
            settings: settings,
          ),
          password: password,
        );
        if (!mounted) return;
        open ? widget.onOpen(saved) : widget.onDone();
      } else {
        await widget.ssh.saveGroup(
          SshGroup(
            id: _own!.id,
            name: name!,
            parent: _group,
            settings: settings,
          ),
          password: password,
        );
        if (mounted) widget.onDone();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _failure = l10n.saveFailed;
      });
    }
  }

  bool get _keepsPassword => _was.hasPassword && !_forgetPassword;

  Future<void> _delete() async {
    final l10n = L10n.of(context);
    final name = _host?.name ?? _own!.name;
    final sure = await confirmDelete(
      context,
      l10n.deleteTitle(name),
      _host != null ? l10n.deleteHostBody : l10n.deleteGroupBody,
    );
    if (!sure) return;
    try {
      await (_host != null
          ? widget.ssh.deleteHost(_host)
          : widget.ssh.deleteGroup(_own!));
      if (mounted) widget.onDone();
    } catch (_) {
      if (mounted) setState(() => _failure = l10n.saveFailed);
    }
  }

  /// "From Production: deploy", or nothing when no group above sets it.
  String? _from<T>(T? Function(SshSettings) read, String Function(T) show) {
    final found = widget.ssh.inherited(_group, read);
    return found == null
        ? null
        : L10n.of(context).inheritedFrom(found.$1.name, show(found.$2));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    const gap = SizedBox(height: 14);
    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_host != null) ...[..._addressFields(l10n), gap],
        TextField(
          controller: _name,
          autofocus: _own != null && _isNew,
          textInputAction: TextInputAction.next,
          onEditingComplete: _enter,
          decoration: InputDecoration(
            labelText: _host != null ? l10n.nameOptional : l10n.name,
            errorText: _wrong[-2],
          ),
        ),
        if (_own != null) ...[
          const SizedBox(height: 20),
          Text(l10n.groupHow, style: theme.textTheme.bodySmall),
        ],
        gap,
        _groupField(l10n),
        gap,
        TextField(
          controller: _user,
          textInputAction: TextInputAction.next,
          onEditingComplete: _enter,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: l10n.userName,
            helperText: _from((s) => s.user, (user) => user),
          ),
        ),
        gap,
        TextField(
          controller: _password,
          textInputAction: _last(_host == null),
          onEditingComplete: _enter,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: l10n.password,
            helperText: _keepsPassword
                ? l10n.passwordSaved
                : _forgetPassword
                ? l10n.passwordGoes
                : _from(
                        (s) => s.hasPassword ? true : null,
                        (_) => l10n.passwordHidden,
                      ) ??
                      l10n.passwordAsked,
            helperMaxLines: 3,
            suffixIcon: !_keepsPassword
                ? null
                : IconButton(
                    onPressed: () => setState(() => _forgetPassword = true),
                    tooltip: l10n.passwordRemove,
                    icon: const Icon(Icons.delete_outline),
                  ),
          ),
        ),
        if (widget.ssh.keys.isNotEmpty) ...[
          gap,
          Choice<String?>(
            label: l10n.key,
            value: widget.ssh.keys.any((k) => k.id == _key) ? _key : null,
            helper: _key != null
                ? null
                : _from(
                    (s) => s.key,
                    (id) =>
                        widget.ssh.keys
                            .where((k) => k.id == id)
                            .firstOrNull
                            ?.name ??
                        id,
                  ),
            options: {
              null: l10n.keyThisDevice,
              for (final key in widget.ssh.keys) key.id: key.name,
            },
            onChanged: (key) => setState(() => _key = key),
          ),
        ],
        if (_host != null) ...[
          gap,
          TextField(
            controller: _tags,
            textInputAction: _last(true),
            onEditingComplete: _enter,
            decoration: InputDecoration(
              labelText: l10n.tags,
              helperText: l10n.tagsHow,
            ),
          ),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Semantics(
            expanded: _more,
            child: TextButton.icon(
              onPressed: () => setState(() => _more = !_more),
              icon: Icon(_more ? Icons.expand_less : Icons.expand_more),
              label: Text(l10n.moreSettings),
            ),
          ),
        ),
        if (_more) ..._moreFields(l10n, gap),
        if (_failure case final failure?) ...[
          gap,
          Semantics(
            liveRegion: true,
            child: Text(
              failure,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        if (_host != null) ...[
          FilledButton(
            onPressed: _saving ? null : () => _save(open: true),
            child: Text(l10n.saveAndConnect),
          ),
          const SizedBox(height: 4),
          FilledButton.tonal(
            onPressed: _saving ? null : _save,
            child: Text(l10n.save),
          ),
        ] else
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(l10n.save),
          ),
        if (!_isNew) ...[
          const SizedBox(height: 12),
          if (_host case final host?)
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => LookPage(host: host.key, hostName: host.name),
                ),
              ),
              child: Text(l10n.lookOf(host.name)),
            ),
          TextButton(
            onPressed: _delete,
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
            child: Text(l10n.delete),
          ),
        ],
      ],
    );
    return ListenableBuilder(
      listenable: Listenable.merge(_fields),
      builder: (context, child) => PopScope(
        canPop: _now == _before,
        onPopInvokedWithResult: (left, _) {
          if (!left) _leave();
        },
        child: child!,
      ),
      child: FormKeys(onEscape: _leave, onSubmit: _submit, child: form),
    );
  }

  List<Widget> _addressFields(L10n l10n) => [
    for (final (i, field) in _addresses.indexed)
      Padding(
        key: ObjectKey(field),
        padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: field,
                autofocus: _isNew && i == 0,
                textInputAction: TextInputAction.next,
                onEditingComplete: _enter,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.url,
                inputFormatters: [
                  FilteringTextInputFormatter.deny(RegExp(r'\s')),
                ],
                decoration: InputDecoration(
                  labelText: i == 0
                      ? l10n.hostAddress
                      : l10n.hostAddressNext('${i + 1}'),
                  helperText: i == 0 ? l10n.hostAddressHint : null,
                  helperMaxLines: 2,
                  errorText: _wrong[i],
                ),
              ),
            ),
            if (i > 0) ...[
              IconButton(
                onPressed: () => setState(
                  () => _addresses.insert(i - 1, _addresses.removeAt(i)),
                ),
                tooltip: l10n.moveUp,
                icon: const Icon(Icons.arrow_upward, size: 20),
              ),
              IconButton(
                onPressed: () =>
                    setState(() => _addresses.removeAt(i).dispose()),
                tooltip: l10n.remove,
                icon: const Icon(Icons.close, size: 20),
              ),
            ],
          ],
        ),
      ),
    Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        onPressed: () =>
            setState(() => _addresses.add(TextEditingController())),
        icon: const Icon(Icons.add),
        label: Text(l10n.addAddress),
      ),
    ),
  ];

  Widget _groupField(L10n l10n) {
    // A group can't go into itself or into anything inside it.
    bool inside(SshGroup? g) {
      final seen = <String>{};
      for (; g != null && seen.add(g.id); g = widget.ssh.group(g.parent)) {
        if (g.id == _own?.id) return true;
      }
      return false;
    }

    return Choice<String?>(
      label: l10n.group,
      value: widget.ssh.group(_group) == null ? null : _group,
      options: {
        null: l10n.none,
        for (final g in widget.ssh.groups)
          if (_own == null || _isNew || !inside(g)) g.id: g.name,
      },
      onChanged: (group) => setState(() => _group = group),
    );
  }

  List<Widget> _moreFields(L10n l10n, Widget gap) {
    final others = {
      for (final h in widget.ssh.hosts)
        if (h.id != _host?.id && !_jumps.contains(h.id)) h.id: h.name,
    };
    String names(List<String> ids) =>
        [for (final id in ids) widget.ssh.host(id)?.name ?? id].join(', ');
    return [
      const SizedBox(height: 8),
      for (final (i, id) in _jumps.indexed)
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.jumpStep('${i + 1}', widget.ssh.host(id)?.name ?? id),
              ),
            ),
            IconButton(
              onPressed: () =>
                  setState(() => _jumps = [..._jumps]..removeAt(i)),
              tooltip: l10n.remove,
              icon: const Icon(Icons.close, size: 20),
            ),
          ],
        ),
      if (others.isNotEmpty)
        Choice<String?>(
          key: ValueKey(_jumps.length),
          label: _jumps.isEmpty ? l10n.jump : l10n.jumpNext,
          value: null,
          helper: _jumps.isEmpty
              ? _from((s) => s.jumps, names) ?? l10n.jumpHow
              : null,
          options: {null: l10n.none, ...others},
          onChanged: (id) {
            if (id != null) setState(() => _jumps = [..._jumps, id]);
          },
        ),
      gap,
      Choice<SshProxyKind?>(
        label: l10n.proxy,
        value: _proxyKind,
        helper: _proxyKind != null
            ? null
            : _from((s) => s.proxy, (p) => formatAddress(p.address)),
        options: {
          null: l10n.none,
          SshProxyKind.socks5: 'SOCKS5',
          SshProxyKind.http: 'HTTP',
        },
        onChanged: (kind) => setState(() => _proxyKind = kind),
      ),
      if (_proxyKind != null) ...[
        gap,
        TextField(
          controller: _proxy,
          textInputAction: TextInputAction.next,
          onEditingComplete: _enter,
          autocorrect: false,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: l10n.proxyAddress,
            errorText: _wrong[-1],
          ),
        ),
      ],
      gap,
      TextField(
        controller: _startup,
        textInputAction: TextInputAction.next,
        onEditingComplete: _enter,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: l10n.startup,
          helperText: _from((s) => s.startup, (c) => c) ?? l10n.startupHow,
        ),
      ),
      gap,
      TextField(
        controller: _variables,
        autocorrect: false,
        enableSuggestions: false,
        minLines: 1,
        maxLines: 5,
        keyboardType: TextInputType.multiline,
        decoration: InputDecoration(
          labelText: l10n.variables,
          helperText:
              _from((s) => s.variables, (v) => v.keys.join(', ')) ??
              l10n.variablesHow,
          errorText: _wrong[-3],
        ),
      ),
      gap,
      Choice<SshKeeper?>(
        label: l10n.keeper,
        value: _keeper,
        helper: l10n.keeperHow,
        options: {
          null: l10n.keeperAuto,
          SshKeeper.tmux: 'tmux',
          SshKeeper.screen: 'screen',
          SshKeeper.nothing: l10n.keeperNone,
        },
        onChanged: (keeper) => setState(() => _keeper = keeper),
      ),
    ];
  }
}
