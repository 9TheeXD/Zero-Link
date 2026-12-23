import 'package:material_ui/material_ui.dart';

import '../cards.dart';
import '../l10n/l10n.dart';
import 'deck.dart';
import 'key_pages.dart';
import 'ssh.dart';
import 'terminal_prefs.dart';

/// Stands where the bar of keys was while the panel is open.
class PanelTabs extends StatelessWidget {
  const PanelTabs(this.deck, {super.key, required this.onEdit});

  final Deck deck;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Row(
      children: [
        const SizedBox(width: 4),
        Expanded(
          child: Row(
            children: [
              for (final (commands, name) in [
                (false, l10n.panelKeys),
                (true, l10n.panelCommands),
              ])
                Flexible(
                  child: Selectable(
                    selected: deck.commands == commands,
                    onTap: () => deck.showKeys(commands: commands),
                    shape: const SlantBorder(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textScaler: TextScaler.noScaling,
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          onPressed: onEdit,
          tooltip: deck.commands ? l10n.editCommands : l10n.editKeys,
          icon: const Icon(Icons.tune),
        ),
      ],
    );
  }
}

/// All keys in the keyboard's place, a group for each of the user's pages, or the saved commands.
class KeyPanel extends StatelessWidget {
  const KeyPanel({
    super.key,
    required this.ssh,
    required this.commands,
    required this.pages,
    required this.keyFor,
    required this.onSend,
  });

  final SshBackend ssh;
  final bool commands;
  final List<KeyPage> pages;
  final Widget Function(PadKey) keyFor;
  final ValueChanged<SshSnippet> onSend;

  @override
  Widget build(BuildContext context) =>
      commands ? _commands(context) : _keys(context);

  Widget _keys(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // As many keys as on a phone would be too wide on a tablet.
      final times = (box.maxWidth / 420).round().clamp(1, 4);
      return CustomScrollView(
        key: const PageStorageKey('keys'),
        primary: false,
        slivers: [
          for (final page in pages)
            if (page.keys.isNotEmpty && (page.grid || page.inPanel)) ...[
              if (page.name.isNotEmpty)
                SliverToBoxAdapter(child: _GroupTitle(page.name)),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
                sliver: SliverGrid.list(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: page.columns * times,
                    mainAxisExtent: page.height,
                  ),
                  children: [for (final key in page.keys) keyFor(key)],
                ),
              ),
            ],
        ],
      );
    },
  );

  Widget _commands(BuildContext context) {
    if (ssh.snippets.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          L10n.of(context).snippetsEmpty,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      );
    }
    return GridView(
      key: const PageStorageKey('commands'),
      primary: false,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 12),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 360,
        mainAxisExtent: MediaQuery.textScalerOf(context).scale(40) + 20,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
      ),
      children: [
        for (final snippet in ssh.snippets) _command(context, snippet),
      ],
    );
  }

  Widget _command(BuildContext context, SshSnippet snippet) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: true,
      child: Material(
        color: colors.surfaceContainerHigh,
        shape: const SlantBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onSend(snippet),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        snippet.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge,
                      ),
                      Text(
                        snippet.text.trim().split('\n').first,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: terminalFonts.first,
                        ),
                      ),
                    ],
                  ),
                ),
                if (snippet.run) ...[
                  const SizedBox(width: 10),
                  Icon(
                    Icons.keyboard_return,
                    size: 18,
                    color: colors.primary,
                    semanticLabel: L10n.of(context).snippetRun,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The slash of our mark goes before the name of each group.
class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.name);

  final String name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      child: Row(
        children: [
          Container(
            width: 11,
            height: 14,
            decoration: ShapeDecoration(
              color: theme.colorScheme.primary,
              shape: const SlantBorder(lean: 6, radius: 1),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(name, style: theme.textTheme.labelLarge),
            ),
          ),
        ],
      ),
    );
  }
}
