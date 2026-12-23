import CoreVideo
import Flutter

/// The newest picture of a decoder in Rust.
private final class VideoTexture: NSObject, FlutterTexture {
  private let registry: FlutterTextureRegistry
  private let lock = NSLock()
  private var picture: CVPixelBuffer?
  private(set) var id: Int64 = 0

  init(_ registry: FlutterTextureRegistry) {
    self.registry = registry
    super.init()
    id = registry.register(self)
  }

  /// From the thread that decodes.
  func show(_ picture: CVPixelBuffer) {
    lock.lock()
    self.picture = picture
    lock.unlock()
    DispatchQueue.main.async { self.registry.textureFrameAvailable(self.id) }
  }

  func copyPixelBuffer() -> Unmanaged<CVPixelBuffer>? {
    lock.lock()
    defer { lock.unlock() }
    return picture.map { Unmanaged.passRetained($0) }
  }

  func unregister() {
    registry.unregisterTexture(id)
  }
}

private let lock = NSLock()
private var textures: [Int64: VideoTexture] = [:]

private func texture(_ id: Int64) -> VideoTexture? {
  lock.lock()
  defer { lock.unlock() }
  return textures[id]
}

private typealias Show = @convention(c) (Int64, UnsafeRawPointer) -> Void

private let show: Show = { id, picture in
  texture(id)?.show(Unmanaged<CVPixelBuffer>.fromOpaque(picture).takeUnretainedValue())
}

/// `crates/core-media/src/ios.rs`, which is in a framework that this one cannot link to.
private struct Decoders {
  let set: @convention(c) (Int64, Show?) -> Void
  let remove: @convention(c) (Int64) -> Void

  init?() {
    // All that is loaded: RTLD_DEFAULT, a macro that Swift does not see.
    let everywhere = UnsafeMutableRawPointer(bitPattern: -2)
    guard let set = dlsym(everywhere, "zl_video_set"),
      let remove = dlsym(everywhere, "zl_video_remove")
    else { return nil }
    self.set = unsafeBitCast(set, to: (@convention(c) (Int64, Show?) -> Void).self)
    self.remove = unsafeBitCast(remove, to: (@convention(c) (Int64) -> Void).self)
  }
}

public final class ZlVideoPlugin: NSObject, FlutterPlugin {
  private let registry: FlutterTextureRegistry
  private lazy var decoders = Decoders()

  private init(_ registry: FlutterTextureRegistry) {
    self.registry = registry
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "zl_video", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(ZlVideoPlugin(registrar.textures()), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let decoders = decoders else {
      return result(
        FlutterError(code: "library", message: "The Rust library has no decoder", details: nil))
    }
    if call.method == "create" {
      let texture = VideoTexture(registry)
      lock.lock()
      textures[texture.id] = texture
      lock.unlock()
      decoders.set(texture.id, show)
      return result(texture.id)
    }
    guard let id = (call.arguments as? NSNumber)?.int64Value else {
      return result(FlutterMethodNotImplemented)
    }
    switch call.method {
    // May arrive after `dispose`.
    case "show": if texture(id) != nil { decoders.set(id, show) }
    case "hide": if texture(id) != nil { decoders.set(id, nil) }
    case "dispose":
      decoders.remove(id)
      lock.lock()
      let texture = textures.removeValue(forKey: id)
      lock.unlock()
      texture?.unregister()
    default: return result(FlutterMethodNotImplemented)
    }
    result(nil)
  }
}
