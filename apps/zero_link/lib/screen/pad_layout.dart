import 'dart:convert';
import 'dart:math';
import 'dart:ui';

/// Whose signs the controller on this screen has, and where its parts are at first. What the other
/// device gets is the same for all: the button that is at this place on a controller for the Xbox.
enum PadStyle { xbox, playstation, nintendo, retro }

/// All that a controller on this screen can have.
enum PadPart {
  leftTrigger(Size(74, 48)),
  leftBumper(Size(74, 48)),
  leftStick(Size.square(104)),
  cross(Size.square(144)),
  rightBumper(Size(74, 48)),
  rightTrigger(Size(74, 48)),
  buttons(Size.square(144)),
  rightStick(Size.square(104)),
  start(Size.square(48)),
  back(Size.square(48)),
  guide(Size.square(48)),
  // Each on its own, for whoever adds it.
  a(Size.square(56)),
  b(Size.square(56)),
  x(Size.square(56)),
  y(Size.square(56)),
  leftPress(Size.square(56)),
  rightPress(Size.square(56));

  const PadPart(this.size);

  final Size size;

  /// The small ones between the thumbs keep their size, or they would be too small to hit.
  bool get isSmall => this == start || this == back || this == guide;
}

/// Where a part was put: of the room that is left beside it, from 0 to 1, so that it is on the screen
/// of any device.
class PadSpot {
  const PadSpot(this.x, this.y, this.size);

  /// What a part gets that is put at [center].
  PadSpot.at(Offset center, Size part, Size room, this.size)
    : x = _place(center.dx - part.width / 2, room.width - part.width),
      y = _place(center.dy - part.height / 2, room.height - part.height);

  static double _place(double at, double free) =>
      free <= 0 ? 0 : (at / free).clamp(0, 1);

  static PadSpot? read(Object? saved) => switch (saved) {
    [final num x, final num y, final num size] => PadSpot(
      x.toDouble().clamp(0, 1),
      y.toDouble().clamp(0, 1),
      size.toDouble().clamp(smallest, largest),
    ),
    _ => null,
  };

  static const smallest = 0.5, largest = 2.5;

  final double x, y;

  /// How many times as large as usual.
  final double size;

  List<double> save() => [x, y, size];
}

typedef PadSpots = Map<PadPart, PadSpot?>;

/// A controller for this screen as its owner arranged it.
class PadLayout {
  PadLayout(this.style, {this.name = ''});

  final PadStyle style;

  /// Empty for the ones that are always there, one of each style.
  String name;

  /// What is not as at first, on a screen that is held sideways and upright. Null for a part that is
  /// taken away.
  final PadSpots wide = {}, tall = {};

  PadSpots spots(bool isWide) => isWide ? wide : tall;

  PadLayout copy(String name) => PadLayout(style, name: name)
    ..wide.addAll(wide)
    ..tall.addAll(tall);

  static PadLayout? read(Object? saved) {
    if (saved is! Map) return null;
    final style = PadStyle.values.asNameMap()[saved['style']];
    if (style == null) return null;
    final name = saved['name'];
    final layout = PadLayout(style, name: name is String ? name : '');
    for (final (spots, key) in [(layout.wide, 'wide'), (layout.tall, 'tall')]) {
      if (saved[key] case final Map<String, dynamic> parts) {
        for (final MapEntry(:key, :value) in parts.entries) {
          final part = PadPart.values.asNameMap()[key];
          final spot = PadSpot.read(value);
          if (part != null && (spot != null || value == null)) {
            spots[part] = spot;
          }
        }
      }
    }
    return layout;
  }

  Map<String, Object?> save() => {
    'style': style.name,
    if (name.isNotEmpty) 'name': name,
    'wide': {for (final e in wide.entries) e.key.name: e.value?.save()},
    'tall': {for (final e in tall.entries) e.key.name: e.value?.save()},
  };

  /// Of what one thumb reaches, at 100 percent.
  static const _half = Size(152, 312);

  /// Where a part is at first: its left upper corner in the left half, in the right one, or in the
  /// column between them.
  (int, Offset)? _first(PadPart part) => switch ((style, part)) {
    (PadStyle.retro, PadPart.leftBumper) => (-1, const Offset(0, 108)),
    (PadStyle.retro, PadPart.rightBumper) => (1, const Offset(78, 108)),
    (PadStyle.retro, PadPart.cross) => (-1, const Offset(0, 168)),
    (PadStyle.retro, PadPart.buttons) => (1, const Offset(8, 168)),
    (PadStyle.retro, PadPart.start) => (0, const Offset(0, 52)),
    (PadStyle.retro, PadPart.back) => (0, const Offset(0, 104)),
    (PadStyle.retro, _) => null,
    (PadStyle.playstation, PadPart.cross) => (-1, const Offset(0, 52)),
    (PadStyle.playstation, PadPart.leftStick) => (-1, const Offset(48, 208)),
    (_, PadPart.leftTrigger) => (-1, Offset.zero),
    (_, PadPart.leftBumper) => (-1, const Offset(78, 0)),
    (_, PadPart.leftStick) => (-1, const Offset(0, 52)),
    (_, PadPart.cross) => (-1, const Offset(8, 168)),
    (_, PadPart.rightBumper) => (1, Offset.zero),
    (_, PadPart.rightTrigger) => (1, const Offset(78, 0)),
    (_, PadPart.buttons) => (1, const Offset(8, 52)),
    (_, PadPart.rightStick) => (1, const Offset(0, 208)),
    (_, PadPart.start) => (0, Offset.zero),
    (_, PadPart.back) => (0, const Offset(0, 52)),
    (_, PadPart.guide) => (0, const Offset(0, 104)),
    _ => null,
  };

  /// Where every part is in [room], with [size] for all of them.
  Map<PadPart, Rect> arrange(Size room, double size, {required bool isWide}) {
    final fit = max(
      0.1,
      [
        size,
        // Between the halves there are the small buttons.
        (room.width - 52) / 2 / _half.width,
        room.height / _half.height,
      ].reduce(min),
    );
    final spots = this.spots(isWide);
    final places = <PadPart, Rect>{};
    for (final part in PadPart.values) {
      final scale = part.isSmall ? 1.0 : fit;
      if (spots[part] case final spot?) {
        final whole = part.size * scale * spot.size;
        final least = min(
          1.0,
          min(room.width / whole.width, room.height / whole.height),
        );
        final side = whole * least;
        places[part] =
            Offset(
              (room.width - side.width) * spot.x,
              (room.height - side.height) * spot.y,
            ) &
            side;
      } else if (!spots.containsKey(part)) {
        final (half, at) = _first(part) ?? (null, Offset.zero);
        if (half == null) continue;
        final corner = switch (half) {
          < 0 => Offset(0, room.height - _half.height * fit),
          > 0 => Offset(
            room.width - _half.width * fit,
            room.height - _half.height * fit,
          ),
          _ => Offset((room.width - 48) / 2, room.height - 152),
        };
        places[part] = (corner + at * scale) & part.size * scale;
      }
    }
    return places;
  }
}

/// All arranged controllers, and which one is in use.
class PadLayouts {
  final all = [for (final style in PadStyle.values) PadLayout(style)];
  late PadLayout chosen = all.first;

  void read(String? saved) {
    if (saved == null) return;
    final List<Object?> list;
    try {
      list = jsonDecode(saved) as List<Object?>;
    } on Object {
      return;
    }
    for (final item in list) {
      var layout = PadLayout.read(item);
      if (layout == null) continue;
      if (layout.name.isEmpty) {
        final own = all.firstWhere((o) => o.style == layout!.style);
        own.wide.addAll(layout.wide);
        own.tall.addAll(layout.tall);
        layout = own;
      } else {
        all.add(layout);
      }
      if ((item! as Map)['chosen'] == true) chosen = layout;
    }
  }

  String save() => jsonEncode([
    for (final layout in all)
      {...layout.save(), if (layout == chosen) 'chosen': true},
  ]);
}
