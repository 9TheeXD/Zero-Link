import 'package:material_ui/material_ui.dart';

import '../cards.dart';
import '../l10n/l10n.dart';
import '../theme.dart';
import 'ssh.dart';

/// Distributions share the server icon; the colour is their own, their logos are not ours to use.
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
  const HostsPage({super.key, required this.ssh, required this.onOpen});

  final SshBackend ssh;
  final ValueChanged<SshSession> onOpen;

  @override
  State<HostsPage> createState() => _HostsPageState();
}

class _HostsPageState extends State<HostsPage> {
  final _search = TextEditingController();
  String? _group;
  String? _tag;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _connect(SshTarget target) {
    _search.clear();
    widget.onOpen(widget.ssh.openTarget(target));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.ssh, _search]),
    builder: (context, _) => _content(context),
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
        if (!everywhere && g.parent == _group ||
            query.isNotEmpty && g.name.toLowerCase().contains(query))
          g,
    ];
    final hosts = [
      for (final h in ssh.hosts)
        if (everywhere
            ? (_tag == null || h.tags.contains(_tag)) && _matches(h, query)
            : h.group == _group)
          h,
    ];
    final tags = {for (final h in ssh.hosts) ...h.tags}.toList()..sort();
    return PageBody(
      children: [
        TextField(
          controller: _search,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.go,
          onSubmitted: (_) {
            if (target != null) {
              _connect(target);
            } else if (hosts.length == 1) {
              widget.onOpen(ssh.open(hosts.single));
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
              // shortcut: does nothing yet, the host editor comes with the rest of the SSH screens.
              onPressed: () {},
              icon: const Icon(Icons.add),
              label: Text(l10n.newHost),
            ),
            for (final tag in tags)
              FilterChip(
                label: Text(tag),
                selected: _tag == tag,
                onSelected: (on) => setState(() => _tag = on ? tag : null),
              ),
          ],
        ),
        if (group != null && !everywhere)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => setState(() => _group = group.parent),
              icon: const Icon(Icons.arrow_back),
              label: Text(group.name),
            ),
          ),
        if (groups.isNotEmpty)
          CardGrid(
            title: l10n.groups,
            children: [
              for (final g in groups)
                EntityCard(
                  tile: const IconTile(Icons.folder, TileColors.teal),
                  title: g.name,
                  line: l10n.hostCount(_count(g)),
                  onTap: () => setState(() {
                    _group = g.id;
                    _tag = null;
                    _search.clear();
                  }),
                ),
            ],
          ),
        if (hosts.isNotEmpty)
          CardGrid(
            title: l10n.hosts,
            children: [for (final h in hosts) _card(h, l10n, theme)],
          ),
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
    ?h.user,
    ...h.tags,
    for (final a in h.addresses) a.host,
  ].any((text) => text.toLowerCase().contains(query));

  Widget _card(SshHost h, L10n l10n, ThemeData theme) {
    final running = widget.ssh.sessions.where((s) => s.host == h).length;
    final address = h.addresses.first.host;
    return EntityCard(
      tile: hostTile(h.os),
      title: h.name,
      line: [
        h.user == null ? address : '${h.user}@$address',
        if (h.tags.isNotEmpty) h.tags.join(', '),
      ].join(' · '),
      trailing: running == 0
          ? null
          : Text(
              l10n.sessionCount(running),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
      onTap: () => widget.onOpen(widget.ssh.open(h)),
    );
  }
}
