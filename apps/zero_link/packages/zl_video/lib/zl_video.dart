import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const _channel = MethodChannel('zl_video');

/// What a decoder in Rust draws to, found there by [id]. Only on Android so far.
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

/// Shows [texture] as large as fits, undistorted. [size] is that of the frames, as the viewer
/// reports it.
class VideoView extends StatelessWidget {
  const VideoView({super.key, required this.texture, required this.size});

  final VideoTexture texture;
  final Size size;

  /// H.264 codes whole blocks of 16 pixels, and the Android decoder leaves the padding in.
  static double _coded(double pixels) => (pixels / 16).ceil() * 16;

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
