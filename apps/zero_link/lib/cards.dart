import 'package:material_ui/material_ui.dart';

/// The coloured square every card starts with.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, this.color, {super.key, this.size = 40});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(size / 4),
    ),
    child: Icon(icon, size: size * 0.55, color: Colors.white),
  );
}

/// A tile, a strong name and one quiet line. Tapping it opens the thing.
class EntityCard extends StatelessWidget {
  const EntityCard({
    super.key,
    required this.tile,
    required this.title,
    this.line,
    this.lineColor,
    this.trailing,
    this.selected = false,
    this.onTap,
  });

  final Widget tile;
  final String title;
  final String? line;
  final Color? lineColor;
  final Widget? trailing;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final text = theme.textTheme;
    // With large text there is no room beside the name.
    final below = MediaQuery.textScalerOf(context).scale(10) > 13;
    final trailing = this.trailing;
    return Material(
      color: selected
          ? colors.surfaceContainerHighest
          : colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: FocusRing(
        radius: 14,
        child: InkWell(
          onTap: onTap,
          hoverColor: colors.onSurface.withValues(alpha: 0.05),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  tile,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: text.titleSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (line case final line?)
                          Text(
                            line,
                            style: text.bodySmall?.copyWith(color: lineColor),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        if (below && trailing != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: trailing,
                          ),
                      ],
                    ),
                  ),
                  if (!below && trailing != null) ...[
                    const SizedBox(width: 12),
                    trailing,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Outlines whatever inside it has keyboard focus.
class FocusRing extends StatefulWidget {
  const FocusRing({super.key, required this.radius, required this.child});

  final double radius;
  final Widget child;

  @override
  State<FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<FocusRing> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onFocusChange: (focused) => setState(() => _focused = focused),
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.radius),
        border:
            _focused &&
                FocusManager.instance.highlightMode ==
                    FocusHighlightMode.traditional
            ? Border.all(
                color: Theme.of(context).colorScheme.onSurface,
                width: 2,
              )
            : null,
      ),
      child: widget.child,
    ),
  );
}

/// A titled grid of cards, with as many columns as fit.
class CardGrid extends StatelessWidget {
  const CardGrid({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  static const _gap = 10.0;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionTitle(title),
      LayoutBuilder(
        builder: (context, box) {
          final least = MediaQuery.textScalerOf(context).scale(280);
          final columns = ((box.maxWidth + _gap) / (least + _gap))
              .floor()
              .clamp(1, 6);
          final width = (box.maxWidth - _gap * (columns - 1)) / columns;
          return Wrap(
            spacing: _gap,
            runSpacing: _gap,
            children: [
              for (final child in children)
                // Rounding must not push the last card of a row to the next.
                SizedBox(width: width - 0.01, child: child),
            ],
          );
        },
      ),
    ],
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 10),
    child: Semantics(
      header: true,
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

/// The scrolling middle of every section.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: box.maxWidth < 600
          // Under an app bar, which brings its own space.
          ? EdgeInsets.fromLTRB(
              16,
              Scaffold.maybeOf(context)?.hasAppBar ?? false ? 4 : 20,
              16,
              20,
            )
          : const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}
