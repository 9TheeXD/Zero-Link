import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../widgets.dart';
import 'input_prefs.dart';
import 'pad_editor.dart';

/// How fast the pointer goes here, how a zoomed picture follows it, and how the controllers of this
/// device work.
class InputOptions extends StatelessWidget {
  const InputOptions(
    this.prefs, {
    super.key,
    required this.pointer,
    required this.controller,
    required this.onArrange,
  });

  final InputPrefs prefs;

  /// Which of these parts there is something to choose for.
  final bool pointer, controller;

  /// Opens what arranges the controller of this screen.
  final VoidCallback onArrange;

  Widget _slider(String label, InputPref pref) => SettingSlider(
    label: label,
    value: prefs[pref].toDouble(),
    min: pref.min.toDouble(),
    max: pref.max.toDouble(),
    divisions: (pref.max - pref.min) ~/ 5,
    format: (value) => '${value.round()}%',
    onChanged: (value, save) => prefs.set(pref, value.round(), save: save),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: prefs,
      builder: (context, _) => AlertDialog(
        title: Text(l10n.inputOptions),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (pointer) ...[
                  _slider(l10n.pointerSpeed, InputPref.speed),
                  _slider(l10n.pointerAcceleration, InputPref.acceleration),
                  Semantics(
                    image: true,
                    label: l10n.pointerCurve,
                    child: SizedBox(
                      height: 96,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _Curve(
                          prefs,
                          colors.primary,
                          colors.outlineVariant,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(l10n.pointerCurve, style: text.bodySmall),
                ],
                if (pointer) const SizedBox(height: 20),
                Text(l10n.follow, style: text.bodyMedium),
                RadioGroup(
                  groupValue: prefs.follow,
                  onChanged: (chosen) =>
                      prefs.set(InputPref.follow, chosen!.index),
                  child: Column(
                    children: [
                      for (final follow in Follow.values)
                        RadioListTile(
                          contentPadding: EdgeInsets.zero,
                          value: follow,
                          title: Text(switch (follow) {
                            Follow.edge => l10n.followEdge,
                            Follow.centre => l10n.followCentre,
                            Follow.off => l10n.followOff,
                          }, style: text.bodyMedium),
                        ),
                    ],
                  ),
                ),
                if (controller) ...[
                  const SizedBox(height: 20),
                  PadChoice(prefs),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        onArrange();
                      },
                      icon: const Icon(Icons.open_with),
                      label: Text(l10n.padEdit),
                    ),
                  ),
                  PadLook(prefs),
                  const SizedBox(height: 8),
                  Text(l10n.gyro, style: text.bodyMedium),
                  const SizedBox(height: 8),
                  SegmentedButton<Gyro>(
                    showSelectedIcon: false,
                    segments: [
                      for (final gyro in Gyro.values)
                        ButtonSegment(
                          value: gyro,
                          label: Text(switch (gyro) {
                            Gyro.off => l10n.off,
                            Gyro.stick => l10n.gyroStick,
                            Gyro.mouse => l10n.gyroMouse,
                          }),
                        ),
                    ],
                    selected: {prefs.gyro},
                    onSelectionChanged: (chosen) =>
                        prefs.set(InputPref.gyro, chosen.single.index),
                  ),
                  if (prefs.gyro != Gyro.off) ...[
                    const SizedBox(height: 12),
                    _slider(l10n.gyroSpeed, InputPref.gyroSpeed),
                  ],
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
      ),
    );
  }
}

/// How fast the pointer is, upwards, for how fast the hand is, to the right.
class _Curve extends CustomPainter {
  _Curve(this.prefs, this.line, this.frame) : super(repaint: prefs);

  final InputPrefs prefs;
  final Color line, frame;

  /// Of the hand, at the right edge: about as fast as one gets, in pixels per millisecond.
  static const _fastest = 5.0;

  @override
  void paint(Canvas canvas, Size size) {
    // Always the same scale, or the line would look the same at any speed.
    const top = _fastest * 4;
    final path = Path()..moveTo(0, size.height);
    for (var x = 1.0; x <= size.width; x++) {
      final hand = x / size.width * _fastest;
      path.lineTo(x, size.height * (1 - hand * prefs.curve(hand) / top));
    }
    canvas
      ..clipRect(Offset.zero & size)
      ..drawRect(
        Offset.zero & size,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = frame,
      )
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = line,
      );
  }

  @override
  bool shouldRepaint(_Curve old) => old.line != line || old.frame != frame;
}
