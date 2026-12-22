import 'package:material_ui/material_ui.dart';

import 'l10n/l10n.dart';
import 'src/rust/api/link.dart' show DeviceKind, DeviceOs;
import 'theme.dart';

/// The zero of our mark, tinted: every thing in a list stands in one.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, this.color, {super.key, this.size = 40});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size * 0.82,
      height: size,
      decoration: ShapeDecoration(
        color: color.withValues(alpha: dark ? 0.32 : 0.14),
        shape: const StadiumBorder(),
      ),
      child: Icon(
        icon,
        size: size * 0.5,
        color: dark ? Color.lerp(color, Colors.white, 0.62) : color,
      ),
    );
  }
}

/// The slash of our mark: the edges of a tab, and the sign of where you are.
class SlantBorder extends OutlinedBorder {
  const SlantBorder({super.side, this.lean = 9, this.radius = 7});

  final double lean, radius;

  Path _path(Rect r) {
    final corners = [
      r.topLeft + Offset(lean, 0),
      r.topRight,
      r.bottomRight - Offset(lean, 0),
      r.bottomLeft,
    ];
    final path = Path();
    for (var i = 0; i < 4; i++) {
      final at = corners[i];
      Offset towards(Offset to) => at + (to - at) / (to - at).distance * radius;
      final from = towards(corners[(i + 3) % 4]);
      final to = towards(corners[(i + 1) % 4]);
      i == 0 ? path.moveTo(from.dx, from.dy) : path.lineTo(from.dx, from.dy);
      path.quadraticBezierTo(at.dx, at.dy, to.dx, to.dy);
    }
    return path..close();
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);
  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _path(rect.deflate(side.strokeInset));
  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    canvas.drawPath(_path(rect.deflate(side.width / 2)), side.toPaint());
  }

  @override
  SlantBorder copyWith({BorderSide? side}) =>
      SlantBorder(side: side ?? this.side, lean: lean, radius: radius);
  @override
  SlantBorder scale(double t) =>
      SlantBorder(side: side.scale(t), lean: lean * t, radius: radius * t);

  @override
  bool operator ==(Object other) =>
      other is SlantBorder &&
      other.side == side &&
      other.lean == lean &&
      other.radius == radius;
  @override
  int get hashCode => Object.hash(side, lean, radius);
}

/// What a device says it is: the icon tells its kind, the colour its system.
Widget deviceTile(DeviceOs os, DeviceKind kind, {double size = 40}) => IconTile(
  switch (kind) {
    DeviceKind.computer => Icons.computer,
    DeviceKind.phone => Icons.smartphone,
    DeviceKind.tablet => Icons.tablet,
    DeviceKind.unknown => Icons.devices,
  },
  switch (os) {
    DeviceOs.windows => TileColors.blue,
    DeviceOs.linux => TileColors.orange,
    DeviceOs.android => TileColors.teal,
    DeviceOs.ios => TileColors.violet,
    DeviceOs.unknown => TileColors.slate,
  },
  size: size,
);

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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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
                            // A coloured line is a state or a failure, to be read whole.
                            maxLines: lineColor == null ? 1 : 3,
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
  const FocusRing({super.key, required this.shape, required this.child});

  final OutlinedBorder shape;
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
      decoration: ShapeDecoration(
        shape: widget.shape.copyWith(
          side:
              _focused &&
                  FocusManager.instance.highlightMode ==
                      FocusHighlightMode.traditional
              ? BorderSide(
                  color: Theme.of(context).colorScheme.onSurface,
                  width: 2,
                )
              : BorderSide.none,
        ),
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
          final least = MediaQuery.textScalerOf(context).scale(300);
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

class TabItem extends StatelessWidget {
  const TabItem({
    super.key,
    required this.tile,
    required this.title,
    required this.selected,
    required this.onTap,
    this.onClose,
    this.mark,
  });

  final Widget tile;
  final String title;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onClose;

  /// Goes after the title.
  final Widget? mark;

  @override
  Widget build(BuildContext context) => Selectable(
    selected: selected,
    onTap: onTap,
    shape: const SlantBorder(),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(width: 18),
        tile,
        const SizedBox(width: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 160),
          child: Text(
            title,
            style: Theme.of(context).textTheme.labelLarge,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        ?mark,
        if (onClose == null)
          const SizedBox(width: 20)
        else
          IconButton(
            onPressed: onClose,
            tooltip: L10n.of(context).closeSession(title),
            iconSize: 16,
            icon: const Icon(Icons.close, size: 16),
          ),
      ],
    ),
  );
}

/// The block behind a chosen sidebar entry or tab.
class Selectable extends StatelessWidget {
  const Selectable({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
    required this.shape,
    this.filled = true,
  });

  final bool filled;

  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final OutlinedBorder shape;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: selected && filled
          ? Theme.of(context).colorScheme.surfaceContainerHighest
          : Colors.transparent,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: FocusRing(
        shape: shape,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: child,
          ),
        ),
      ),
    ),
  );
}
