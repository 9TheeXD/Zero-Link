import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const _channel = MethodChannel('zl_video');

/// What a decoder in Rust draws to, found there by [id].
class VideoTexture {
  VideoTexture._(this.id) {
    // In the background the decoder is given back to the system. The last picture stays.
    _lifecycle = AppLifecycleListener(
      onHide: () => _channel.invokeMethod<void>('hide', id),
      onShow: () => _channel.invokeMethod<void>('show', id),
    );
  }

  final int id;
  late final AppLifecycleListener _lifecycle;

  static Future<VideoTexture> create() async =>
      VideoTexture._((await _channel.invokeMethod<int>('create'))!);

  Future<void> dispose() {
    _lifecycle.dispose();
    return _channel.invokeMethod<void>('dispose', id);
  }
}

/// This app's window, on Windows and Linux.
abstract final class PcWindow {
  static Future<void> fullScreen(bool on) =>
      _channel.invokeMethod<void>('fullScreen', on);

  /// Keys like Alt+Tab come to this app instead of the system, until [releaseKeys]. [onKey] gets
  /// those that do not arrive as key events, by their USB HID usage. False when it is refused.
  static Future<bool> grabKeys(
    void Function(int usage, bool down) onKey,
  ) async {
    _channel.setMethodCallHandler((call) async {
      final {'usage': int usage, 'down': bool down} = call.arguments as Map;
      onKey(usage, down);
    });
    return await _channel.invokeMethod<bool>('grabKeys', true) ?? false;
  }

  static Future<void> releaseKeys() =>
      _channel.invokeMethod<void>('grabKeys', false);
}

/// Shows [texture] as large as fits, undistorted. [size] is that of the frames, as the viewer
/// reports it.
class VideoView extends StatelessWidget {
  const VideoView({super.key, required this.texture, required this.size});

  final VideoTexture texture;
  final Size size;

  /// H.264 codes whole blocks of 16 pixels, and the Android decoder leaves the padding in.
  static double _coded(double pixels) =>
      defaultTargetPlatform == TargetPlatform.android
      ? (pixels / 16).ceil() * 16
      : pixels;

  @override
  Widget build(BuildContext context) {
    final width = _coded(size.width), height = _coded(size.height);
    return FittedBox(
      child: SizedBox.fromSize(
        size: size,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: width,
            maxWidth: width,
            minHeight: height,
            maxHeight: height,
            child: Texture(textureId: texture.id),
          ),
        ),
      ),
    );
  }
}
