import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../l10n/l10n.dart';
import '../src/rust/api/screen.dart' show DisplaySize;
import '../widgets.dart';
import 'remote_screen.dart';

/// How the picture and sound arrive here, and how large the display over there is.
class ViewOptions extends StatelessWidget {
  const ViewOptions(this.screen, {super.key});

  final RemoteScreen screen;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final state = screen.state;
    return ListenableBuilder(
      listenable: screen,
      builder: (context, _) {
        final now = screen.arranged?.current;
        final sizes = screen.arranged?.sizes ?? const <DisplaySize>[];
        bool same(DisplaySize a, DisplaySize? b) =>
            a.width == b?.width && a.height == b?.height;
        final rates = [
          for (final size in sizes)
            if (same(size, now)) size,
        ];
        final shapes = <DisplaySize>[];
        for (final size in sizes) {
          if (!shapes.any((s) => same(s, size))) shapes.add(size);
        }
        return AlertDialog(
          title: Text(l10n.viewOptions),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(l10n.receiveTitle, style: text.titleSmall),
                  for (final quality in Quality.values)
                    _Row(
                      label: switch (quality) {
                        Quality.size => l10n.pictureSize,
                        Quality.fps => l10n.pictureRate,
                        Quality.picture => l10n.pictureQuality,
                        Quality.codec => l10n.videoFormat,
                        Quality.sound => l10n.soundQuality,
                      },
                      value: state.quality(quality),
                      options: {
                        for (final (i, value) in quality.choices.indexed)
                          value: switch (quality) {
                            Quality.size => l10n.upToPixels('$value'),
                            Quality.fps => l10n.hertz('$value'),
                            Quality.picture =>
                              '${_level(l10n, i)} · $value Mbps',
                            Quality.codec => [
                              l10n.videoAutomatic,
                              'H.264',
                              'HEVC (H.265)',
                            ][i],
                            Quality.sound => '${_level(l10n, i)} · $value kbps',
                          },
                      },
                      onChanged: (value) => screen.setQuality(quality, value),
                    ),
                  const SizedBox(height: 8),
                  Text(l10n.receiveHow, style: text.bodySmall),
                  const SizedBox(height: 8),
                  Text(l10n.videoFormatHow, style: text.bodySmall),
                  if (sizes.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text(
                      l10n.displayOf(screen.peer.name),
                      style: text.titleSmall,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(l10n.fitDisplay),
                      value: screen.fits,
                      onChanged: screen.arranging
                          ? null
                          : (on) => screen.setFits(on),
                    ),
                    _Row(
                      label: l10n.displaySize,
                      value: shapes.indexWhere((s) => same(s, now)),
                      options: {
                        for (final (i, s) in shapes.indexed)
                          i: '${s.width} × ${s.height}',
                      },
                      onChanged: screen.arranging
                          ? null
                          : (i) => screen.resize(
                              DisplaySize(
                                width: shapes[i].width,
                                height: shapes[i].height,
                                hz: now?.hz ?? shapes[i].hz,
                              ),
                            ),
                    ),
                    _Row(
                      label: l10n.displayRate,
                      value: rates.indexWhere((s) => s.hz == now?.hz),
                      options: {
                        for (final (i, s) in rates.indexed)
                          i: l10n.hertz('${s.hz}'),
                      },
                      onChanged: screen.arranging
                          ? null
                          : (i) => screen.resize(rates[i]),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      screen.isExtra
                          ? l10n.displayStays
                          : l10n.displayComesBack,
                      style: text.bodySmall,
                    ),
                  ],
                  if (screen.arrangeError case final error?) ...[
                    const SizedBox(height: 12),
                    Text(
                      l10n.displayNotChanged(error),
                      style: text.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              autofocus: byKeyboard,
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.close),
            ),
          ],
        );
      },
    );
  }

  static String _level(L10n l10n, int i) => [
    l10n.qualityLow,
    l10n.qualityMedium,
    l10n.qualityHigh,
    l10n.qualityHighest,
  ][i];
}

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;

  /// One of the keys of [options], or nothing is chosen.
  final int value;
  final Map<int, String> options;

  /// Null while it cannot be changed.
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: InputDecorator(
      decoration: InputDecoration(labelText: label),
      isEmpty: !options.containsKey(value),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          isExpanded: true,
          isDense: true,
          value: options.containsKey(value) ? value : null,
          items: [
            for (final MapEntry(:key, :value) in options.entries)
              DropdownMenuItem(value: key, child: Text(value)),
          ],
          onChanged: onChanged == null ? null : (chosen) => onChanged!(chosen!),
        ),
      ),
    ),
  );
}
