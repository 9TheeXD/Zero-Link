import 'package:flutter/services.dart';
import 'package:xterm2/xterm.dart';

/// Where [key] moves the end of a selection to. [far] goes by words, and Home and End to the ends of
/// everything. Null when the key does not move it.
CellOffset? moveSelection(
  Buffer buffer,
  CellOffset from,
  LogicalKeyboardKey key, {
  required bool far,
}) {
  final width = buffer.viewWidth;
  int length(int y) => buffer.lines[y].getTrimmedLength(width);
  bool inWord(int x, int y) =>
      !Buffer.defaultWordSeparators.contains(buffer.lines[y].getCodePoint(x));
  // The second half of a wide letter is part of the first.
  bool half(int x, int y) =>
      x > 0 &&
      x < width &&
      buffer.lines[y].getWidth(x) == 0 &&
      buffer.lines[y].getWidth(x - 1) == 2;
  CellOffset down(int lines) =>
      CellOffset(from.x, (from.y + lines).clamp(0, buffer.height - 1));

  var CellOffset(:x, :y) = from;
  switch (key) {
    case LogicalKeyboardKey.arrowLeft:
      if (x == 0) return y == 0 ? from : CellOffset(length(y - 1), y - 1);
      x--;
      if (half(x, y)) x--;
      if (far) {
        while (x > 0 && !inWord(x, y)) {
          x--;
        }
        while (x > 0 && (inWord(x - 1, y) || half(x, y))) {
          x--;
        }
      }
      return CellOffset(x, y);
    case LogicalKeyboardKey.arrowRight:
      final end = length(y);
      if (x >= end) {
        return y == buffer.height - 1 ? from : CellOffset(0, y + 1);
      }
      if (far) {
        while (x < end && (inWord(x, y) || half(x, y))) {
          x++;
        }
        while (x < end && !inWord(x, y)) {
          x++;
        }
      } else {
        x++;
        if (half(x, y)) x++;
      }
      return CellOffset(x, y);
    case LogicalKeyboardKey.arrowUp when !far:
      return down(-1);
    case LogicalKeyboardKey.arrowDown when !far:
      return down(1);
    case LogicalKeyboardKey.pageUp when !far:
      return down(-buffer.viewHeight);
    case LogicalKeyboardKey.pageDown when !far:
      return down(buffer.viewHeight);
    case LogicalKeyboardKey.home:
      return CellOffset(0, far ? 0 : y);
    case LogicalKeyboardKey.end:
      if (far) {
        y = buffer.height - 1;
        while (y > 0 && length(y) == 0) {
          y--;
        }
      }
      return CellOffset(length(y), y);
  }
  return null;
}
