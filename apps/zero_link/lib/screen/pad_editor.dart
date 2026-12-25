import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../widgets.dart';
import 'input_prefs.dart';
import 'on_screen_pad.dart';
import 'pad_layout.dart';

String padName(L10n l10n, PadLayout layout) => layout.name.isNotEmpty
    ? layout.name
    : switch (layout.style) {
        PadStyle.xbox => 'Xbox',
        PadStyle.playstation => 'PlayStation',
        PadStyle.nintendo => 'Nintendo',
        PadStyle.retro => l10n.padRetro,
      };

class PadChoice extends StatelessWidget {
  const PadChoice(this.prefs, {super.key});

  final InputPrefs prefs;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final pads = prefs.pads;
    return Choice(
      // It keeps what it showed first.
      key: ObjectKey(pads.chosen),
      label: l10n.padLayout,
      value: pads.chosen,
      options: {for (final layout in pads.all) layout: padName(l10n, layout)},
      onChanged: (layout) {
        pads.chosen = layout!;
        prefs.padsChanged();
      },
    );
  }
}

/// Lets its owner arrange the controller of this screen, at the place where it will be. Nothing here
/// goes to the other device.
class PadEditor extends StatefulWidget {
  const PadEditor(this.prefs, {super.key, required this.onDone});

  final InputPrefs prefs;
  final VoidCallback onDone;

  @override
  State<PadEditor> createState() => _PadEditorState();
}

class _PadEditorState extends State<PadEditor> {
  /// Parts are easier to line up when they do not go everywhere.
  static const _step = 8.0;

  late final _before = (
    pads: _prefs.pads.save(),
    size: _prefs[InputPref.controllerSize],
    opacity: _prefs[InputPref.controllerOpacity],
  );
  PadPart? _part;
  final _keys = FocusNode();

  /// Of the part that is dragged, before it is lined up.
  Offset? _drag;

  /// The panel is at the lower edge, or only its first line is there, for what is behind it.
  bool _low = false, _folded = false;

  /// As at the last frame.
  Size _room = Size.zero;
  Map<PadPart, Rect> _places = {};
  bool _wide = false;

  InputPrefs get _prefs => widget.prefs;
  PadLayouts get _pads => _prefs.pads;
  PadLayout get _layout => _pads.chosen;
  PadSpots get _spots => _layout.spots(_wide);

  @override
  void initState() {
    super.initState();
    _before;
  }

  @override
  void dispose() {
    _keys.dispose();
    super.dispose();
  }

  void _choose(PadPart? part) {
    setState(() => _part = part);
    _keys.requestFocus();
  }

  void _put(PadPart part, {Offset? center, double? size, bool save = true}) {
    final place = _places[part];
    final now = _spots[part]?.size ?? 1;
    final to = size ?? now;
    _spots[part] = PadSpot.at(
      center ?? place!.center,
      place == null ? part.size : place.size * (to / now),
      _room,
      to,
    );
    _prefs.padsChanged(save: save);
  }

  void _move(PadPart part, Offset to, {bool save = true}) {
    double line(double at) => (at / _step).round() * _step;
    _put(part, center: Offset(line(to.dx), line(to.dy)), save: save);
  }

  void _hide(PadPart part) {
    _spots[part] = null;
    _choose(null);
    _prefs.padsChanged();
  }

  void _add(PadPart part) {
    _put(part, center: _room.center(Offset.zero));
    _choose(part);
  }

  void _reset() {
    _spots.clear();
    _choose(null);
    _prefs.padsChanged();
  }

  void _copy(L10n l10n) {
    final copy = _layout.copy(l10n.copyOf(padName(l10n, _layout)));
    _pads
      ..all.add(copy)
      ..chosen = copy;
    _prefs.padsChanged();
  }

  Future<void> _rename() async {
    final layout = _layout;
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(layout.name),
    );
    if (name == null || !mounted) return;
    layout.name = name;
    _prefs.padsChanged();
  }

  void _delete() {
    final style = _layout.style;
    _pads
      ..all.remove(_layout)
      ..chosen = _pads.all.firstWhere((layout) => layout.style == style);
    _choose(null);
    _prefs.padsChanged();
  }

  void _cancel() {
    _prefs
      ..pads = (PadLayouts()..read(_before.pads))
      ..set(InputPref.controllerSize, _before.size)
      ..set(InputPref.controllerOpacity, _before.opacity)
      ..padsChanged();
    widget.onDone();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final part = _part;
    // Its other parts have a use of their own for the arrows.
    if (event is KeyUpEvent || part == null || !node.hasPrimaryFocus) {
      return KeyEventResult.ignored;
    }
    final by = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => const Offset(-_step, 0),
      LogicalKeyboardKey.arrowRight => const Offset(_step, 0),
      LogicalKeyboardKey.arrowUp => const Offset(0, -_step),
      LogicalKeyboardKey.arrowDown => const Offset(0, _step),
      _ => null,
    };
    final place = _places[part];
    if (by == null || place == null) return KeyEventResult.ignored;
    _move(part, place.center + by);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) widget.onDone();
    },
    child: FormKeys(
      onEscape: widget.onDone,
      child: ListenableBuilder(
        listenable: _prefs,
        builder: (context, _) => Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _choose(null),
              child: ColoredBox(color: Colors.black.withValues(alpha: 0.4)),
            ),
            Padding(
              padding: OnScreenPad.margin,
              child: LayoutBuilder(builder: _build),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _build(BuildContext context, BoxConstraints room) {
    final l10n = L10n.of(context);
    _room = room.biggest;
    _wide = heldSideways(context);
    _places = _layout.arrange(
      _room,
      _prefs[InputPref.controllerSize] / 100,
      isWide: _wide,
    );
    return Stack(
      children: [
        Focus(
          focusNode: _keys,
          autofocus: true,
          onKeyEvent: _onKey,
          child: const SizedBox(),
        ),
        for (final MapEntry(key: part, value: place) in _places.entries)
          Positioned.fromRect(
            key: ValueKey(part),
            rect: place,
            child: _piece(l10n, part, place),
          ),
        // While something is moved, all of the screen is there for it.
        if (_drag == null)
          Align(
            alignment: _low ? Alignment.bottomCenter : Alignment.topCenter,
            child: _panel(context, l10n),
          ),
      ],
    );
  }

  Widget _piece(L10n l10n, PadPart part, Rect place) => Semantics(
    button: true,
    selected: _part == part,
    label: padPartName(l10n, part, _layout.style),
    onTap: () => _choose(part),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      dragStartBehavior: DragStartBehavior.down,
      excludeFromSemantics: true,
      onTap: () => _choose(part),
      onPanStart: (_) => setState(() {
        _part = part;
        _drag = place.center;
      }),
      onPanUpdate: (details) {
        _drag = _drag! + details.delta;
        _move(part, _drag!, save: false);
      },
      onPanEnd: (_) => _dropped(),
      onPanCancel: _dropped,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border.all(
            color: _part == part
                ? Theme.of(context).colorScheme.primary
                : Colors.white54,
            width: _part == part ? 3 : 1,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: ExcludeSemantics(
          child: IgnorePointer(
            child: Opacity(
              opacity: _prefs[InputPref.controllerOpacity] / 100,
              child: PadFace(part, _layout.style, (_) {}),
            ),
          ),
        ),
      ),
    ),
  );

  void _dropped() {
    if (_drag == null) return;
    setState(() => _drag = null);
    _prefs.padsChanged();
  }

  Widget _panel(BuildContext context, L10n l10n) {
    final part = _part;
    final missing = [
      for (final part in PadPart.values)
        if (!_places.containsKey(part)) part,
    ];
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Material(
        elevation: 6,
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: PadChoice(_prefs)),
                  IconButton(
                    onPressed: () => setState(() => _folded = !_folded),
                    tooltip: _folded ? l10n.padUnfold : l10n.padFold,
                    icon: Icon(_folded ? Icons.unfold_more : Icons.unfold_less),
                  ),
                  PopupMenuButton<VoidCallback>(
                    tooltip: l10n.more,
                    onSelected: (act) => act(),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: () => setState(() => _low = !_low),
                        child: Text(l10n.padMovePanel),
                      ),
                      PopupMenuItem(
                        value: () => _copy(l10n),
                        child: Text(l10n.padCopy),
                      ),
                      if (_layout.name.isNotEmpty) ...[
                        PopupMenuItem(value: _rename, child: Text(l10n.rename)),
                        PopupMenuItem(value: _delete, child: Text(l10n.delete)),
                      ],
                    ],
                  ),
                ],
              ),
              if (!_folded) ...[
                const SizedBox(height: 8),
                if (part != null && _places.containsKey(part)) ...[
                  SettingSlider(
                    label: padPartName(l10n, part, _layout.style),
                    value: (_spots[part]?.size ?? 1) * 100,
                    min: PadSpot.smallest * 100,
                    max: PadSpot.largest * 100,
                    divisions: 40,
                    format: (value) => '${value.round()}%',
                    onChanged: (value, save) =>
                        _put(part, size: value / 100, save: save),
                  ),
                  TextButton.icon(
                    onPressed: () => _hide(part),
                    icon: const Icon(Icons.visibility_off_outlined),
                    label: Text(l10n.padHide),
                  ),
                ] else ...[
                  PadLook(_prefs),
                  Text(
                    l10n.padEditHow,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                Wrap(
                  alignment: WrapAlignment.end,
                  children: [
                    if (missing.isNotEmpty)
                      PopupMenuButton<PadPart>(
                        tooltip: l10n.padAdd,
                        icon: const Icon(Icons.add_circle_outline),
                        onSelected: _add,
                        itemBuilder: (_) => [
                          for (final part in missing)
                            PopupMenuItem(
                              value: part,
                              child: Text(
                                padPartName(l10n, part, _layout.style),
                              ),
                            ),
                        ],
                      ),
                    if (_spots.isNotEmpty)
                      TextButton(onPressed: _reset, child: Text(l10n.reset)),
                    TextButton(onPressed: _cancel, child: Text(l10n.cancel)),
                    FilledButton(
                      onPressed: widget.onDone,
                      child: Text(l10n.done),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// How large all of it is, and how much of it can be seen.
class PadLook extends StatelessWidget {
  const PadLook(this.prefs, {super.key});

  final InputPrefs prefs;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (label, pref) in [
          (l10n.controllerSize, InputPref.controllerSize),
          (l10n.controllerOpacity, InputPref.controllerOpacity),
        ])
          SettingSlider(
            label: label,
            value: prefs[pref].toDouble(),
            min: pref.min.toDouble(),
            max: pref.max.toDouble(),
            divisions: (pref.max - pref.min) ~/ 5,
            format: (value) => '${value.round()}%',
            onChanged: (value, save) =>
                prefs.set(pref, value.round(), save: save),
          ),
      ],
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog(this.name);

  final String name;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return AlertDialog(
      title: Text(l10n.rename),
      scrollable: true,
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: 60,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(labelText: l10n.name),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _save, child: Text(l10n.save)),
      ],
    );
  }
}
