import 'package:material_ui/material_ui.dart';

import '../cards.dart';
import '../l10n/l10n.dart';
import '../theme.dart';
import '../widgets.dart';
import 'host_editor.dart';
import 'import_page.dart';
import 'session_page.dart';
import 'session_state.dart';
import 'ssh.dart';

/// Distributions share the server icon; the colour is their own, their logos are not ours to use.
Widget placeTile(SshPlace place, {double size = 40}) => switch (place) {
  SshHost(:final os) => hostTile(os, size: size),
  SshTarget() => hostTile(null, size: size),
  SshDevice(:final os, :final kind) => deviceTile(os, kind, size: size),
};

IconTile hostTile(String? os, {double size = 40}) => switch (os) {
  'windows' => IconTile(Icons.window, TileColors.blue, size: size),
  'macos' => IconTile(Icons.laptop_mac, TileColors.slate, size: size),
  'ubuntu' => IconTile(Icons.dns, TileColors.orange, size: size),
  'debian' => IconTile(Icons.dns, TileColors.pink, size: size),
  'arch' || 'fedora' => IconTile(Icons.dns, TileColors.blue, size: size),
  'raspbian' => IconTile(Icons.memory, TileColors.pink, size: size),
  null => IconTile(Icons.dns, TileColors.slate, size: size),
  _ => IconTile(Icons.dns, TileColors.violet, size: size),
};

class HostsPage extends StatefulWidget {
  const HostsPage({
    super.key,
    required this.ssh,
    required this.onOpen,
    required this.onShow,
    required this.listSessions,
  });

  final SshBackend ssh;
  final ValueChanged<SshHost> onOpen;
  final ValueChanged<SshSession> onShow;

  /// Where no tabs show what is running.
  final bool listSessions;

  @override
  State<HostsPage> createState() => HostsPageState();
}

class HostsPageState extends State<HostsPage> {
  final _search = TextEditingController();
  String? _group;
  String? _tag;

  /// Open in the editor beside the list: a host or a group.
  Object? _edited;
  bool _wide = false;
  var _editorKey = GlobalKey<HostEditorState>();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _connect(SshTarget target) {
    _search.clear();
    widget.onShow(widget.ssh.open(target));
  }

  /// Asks when something typed in the editor beside the list would be lost.
  Future<bool> mayLeave() async =>
      await _editorKey.currentState?.mayLeave() ?? true;

  Future<void> _edit(Object entry) async {
    if (_wide) {
      if (!await mayLeave() || !mounted) return;
      setState(() {
        _edited = entry;
        _editorKey = GlobalKey();
      });
      return;
    }
    final l10n = L10n.of(context);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => PanelPage(
          title: editorTitle(l10n, entry),
          child: HostEditor(
            ssh: widget.ssh,
            entry: entry,
            onOpen: (host) {
              Navigator.pop(context);
              widget.onOpen(host);
            },
            onDone: () => Navigator.pop(context),
          ),
        ),
      ),
    );
  }

  Widget _editor(BuildContext context, Object entry) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    void close() => setState(() => _edited = null);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: SizedBox(
        width: MediaQuery.textScalerOf(context).scale(360).clamp(360, 440),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      editorTitle(l10n, entry),
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () async {
                      if (await mayLeave() && mounted) close();
                    },
                    tooltip: l10n.close,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: HostEditor(
                  key: _editorKey,
                  ssh: widget.ssh,
                  entry: entry,
                  onOpen: (host) {
                    close();
                    widget.onOpen(host);
                  },
                  onDone: close,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _wide = box.maxWidth >= 760;
      final list = ListenableBuilder(
        listenable: Listenable.merge([widget.ssh, _search]),
        builder: (context, _) => _content(context),
      );
      final edited = _edited;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: FocusTraversalGroup(child: list)),
          if (_wide && edited != null)
            FocusTraversalGroup(child: _editor(context, edited)),
        ],
      );
    },
  );

  Widget _content(BuildContext context) {
    final ssh = widget.ssh;
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final query = _search.text.trim().toLowerCase();
    final target = parseSshTarget(_search.text);
    final group = ssh.groups.where((g) => g.id == _group).firstOrNull;
    // A search or a tag looks everywhere; otherwise one level at a time.
    final everywhere = query.isNotEmpty || _tag != null;
    final groups = [
      for (final g in ssh.groups)
        if (!everywhere && ssh.group(g.parent)?.id == group?.id ||
            query.isNotEmpty && g.name.toLowerCase().contains(query))
          g,
    ];
    final hosts = [
      for (final h in ssh.hosts)
        if (everywhere
            ? (_tag == null || h.tags.contains(_tag)) && _matches(h, query)
            : ssh.group(h.group)?.id == group?.id)
          h,
    ];
    final tags = {for (final h in ssh.hosts) ...h.tags}.toList()..sort();
    return PageBody(
      children: [
        if (ssh.problem case final problem?) ...[
          ErrorLine(explainSshFailure(l10n, problem)),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _search,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.go,
          onSubmitted: (_) {
            if (target != null) {
              _connect(target);
            } else if (hosts.length == 1) {
              widget.onOpen(hosts.single);
            }
          },
          decoration: InputDecoration(
            hintText: l10n.hostSearch,
            prefixIcon: const Icon(Icons.search, size: 20),
            suffixIcon: Padding(
              padding: const EdgeInsets.all(4),
              child: FilledButton(
                onPressed: target == null ? null : () => _connect(target),
                child: Text(l10n.connect),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.tonalIcon(
              onPressed: () => _edit(
                SshHost(id: '', name: '', addresses: const [], group: _group),
              ),
              icon: const Icon(Icons.add),
              label: Text(l10n.newHost),
            ),
            FilledButton.tonalIcon(
              onPressed: () =>
                  _edit(SshGroup(id: '', name: '', parent: _group)),
              icon: const Icon(Icons.create_new_folder_outlined),
              label: Text(l10n.newGroup),
            ),
            FilledButton.tonalIcon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => ImportPage(ssh: ssh)),
              ),
              icon: const Icon(Icons.file_open_outlined),
              label: Text(l10n.importHosts),
            ),
          ],
        ),
        if (group != null && !everywhere)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => setState(() => _group = group.parent),
                  tooltip: l10n.back,
                  icon: const Icon(Icons.arrow_back),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(group.name, style: theme.textTheme.titleLarge),
                ),
                IconButton(
                  onPressed: () => _edit(group),
                  tooltip: l10n.edit(group.name),
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
              ],
            ),
          ),
        if (widget.listSessions && !everywhere && ssh.sessions.isNotEmpty)
          CardGrid(
            title: l10n.sessions,
            children: [
              for (final session in ssh.sessions)
                SessionCard(
                  session: session,
                  onTap: () => widget.onShow(session),
                  onClose: () => closeSessions(context, ssh, [session]),
                ),
            ],
          ),
        if (groups.isNotEmpty || tags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final g in groups)
                  ActionChip(
                    avatar: const Icon(Icons.folder_outlined, size: 18),
                    label: Text('${g.name} · ${l10n.hostCount(_count(g))}'),
                    onPressed: () => setState(() {
                      _group = g.id;
                      _tag = null;
                      _search.clear();
                    }),
                  ),
                for (final tag in tags)
                  FilterChip(
                    label: Text(tag),
                    selected: _tag == tag,
                    onSelected: (on) => setState(() => _tag = on ? tag : null),
                  ),
              ],
            ),
          ),
        if (hosts.isNotEmpty) ...[
          SectionTitle(l10n.hosts),
          Material(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: LayoutBuilder(
              builder: (context, box) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, h) in hosts.indexed) ...[
                    if (i > 0) const Divider(indent: 56),
                    _row(
                      h,
                      l10n,
                      theme,
                      wide:
                          box.maxWidth >
                          MediaQuery.textScalerOf(context).scale(620),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        if (groups.isEmpty && hosts.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(
              target != null
                  ? l10n.hostPressEnter
                  : everywhere
                  ? l10n.nothingFound
                  : l10n.hostsEmpty,
              style: theme.textTheme.bodyLarge,
            ),
          ),
      ],
    );
  }

  /// With those in the groups inside it.
  int _count(SshGroup group) =>
      widget.ssh.hosts.where((h) => h.group == group.id).length +
      widget.ssh.groups
          .where((g) => g.parent == group.id)
          .fold(0, (sum, g) => sum + _count(g));

  bool _matches(SshHost h, String query) => [
    h.name,
    ?widget.ssh.userOf(h),
    ...h.tags,
    for (final a in h.addresses) a.host,
  ].any((text) => text.toLowerCase().contains(query));

  Widget _row(SshHost h, L10n l10n, ThemeData theme, {required bool wide}) {
    final running = widget.ssh.sessions.where((s) => s.leadsTo(h)).length;
    final colors = theme.colorScheme;
    final target = SshTarget(
      user: widget.ssh.userOf(h),
      address: h.addresses.first,
    ).name;
    final name = Text(
      h.name,
      style: theme.textTheme.titleSmall,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final address = Text(
      target,
      style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'Zero Link Mono'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final tags = Text(
      h.tags.join(', '),
      style: theme.textTheme.bodySmall,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final sessions = Text(
      running > 0 ? l10n.sessionCount(running) : '',
      style: theme.textTheme.bodySmall?.copyWith(color: colors.primary),
      maxLines: 1,
    );
    return Material(
      color: h == _edited ? colors.surfaceContainerHighest : Colors.transparent,
      child: FocusRing(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: InkWell(
          onTap: () => widget.onOpen(h),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            child: Row(
              children: [
                hostTile(h.os, size: 36),
                const SizedBox(width: 14),
                if (wide) ...[
                  Expanded(flex: 3, child: name),
                  Expanded(flex: 4, child: address),
                  Expanded(flex: 2, child: tags),
                ] else
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [name, address, if (h.tags.isNotEmpty) tags],
                    ),
                  ),
                if (wide)
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: sessions,
                    ),
                  )
                else ...[
                  const SizedBox(width: 8),
                  sessions,
                ],
                IconButton(
                  onPressed: () => _edit(h),
                  tooltip: l10n.edit(h.name),
                  icon: Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
