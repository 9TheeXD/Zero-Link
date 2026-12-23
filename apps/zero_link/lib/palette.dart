import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n/l10n.dart';

typedef PaletteItem = ({
  Widget icon,
  String title,
  String detail,
  VoidCallback run,
});

/// Search over everything, by keyboard. [fallback] turns text that is a command into an item.
Future<void> showPalette(
  BuildContext context,
  List<PaletteItem> items, {
  required String hint,
  PaletteItem? Function(String text)? fallback,
}) => showDialog<void>(
  context: context,
  builder: (_) => _Palette(items: items, hint: hint, fallback: fallback),
);

class _Palette extends StatefulWidget {
  const _Palette({
    required this.items,
    required this.hint,
    required this.fallback,
  });

  final List<PaletteItem> items;
  final String hint;
  final PaletteItem? Function(String text)? fallback;

  @override
  State<_Palette> createState() => _PaletteState();
}

class _PaletteState extends State<_Palette> {
  final _search = TextEditingController();
  int _at = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<PaletteItem> get _found {
    final words = _search.text.toLowerCase().split(RegExp(r'\s+'));
    return [
      ?widget.fallback?.call(_search.text),
      for (final item in widget.items)
        if (words.every('${item.title} ${item.detail}'.toLowerCase().contains))
          item,
    ];
  }

  void _run(PaletteItem item) {
    Navigator.pop(context);
    item.run();
  }

  void _move(int step) {
    final count = _found.length;
    if (count > 0) setState(() => _at = (_at + step) % count);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final found = _found;
    return Dialog(
      alignment: const Alignment(0, -0.6),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 460),
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1),
            const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1),
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  controller: _search,
                  autofocus: true,
                  autocorrect: false,
                  decoration: InputDecoration(
                    hintText: widget.hint,
                    prefixIcon: const Icon(Icons.search, size: 20),
                  ),
                  onChanged: (_) => setState(() => _at = 0),
                  onSubmitted: (_) {
                    // Enter can come before the last letter is drawn.
                    final found = _found;
                    if (_at < found.length) _run(found[_at]);
                  },
                ),
              ),
              Flexible(
                child: found.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        child: Text(l10n.nothingFound),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                        itemCount: found.length,
                        itemBuilder: (context, i) => _row(found[i], i, theme),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(PaletteItem item, int i, ThemeData theme) => Semantics(
    selected: i == _at,
    child: Material(
      color: i == _at
          ? theme.colorScheme.surfaceContainerHighest
          : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _run(item),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                item.icon,
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    item.title,
                    style: theme.textTheme.titleSmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: Text(
                    item.detail,
                    style: theme.textTheme.bodySmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
