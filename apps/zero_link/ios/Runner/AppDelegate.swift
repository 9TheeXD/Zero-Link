import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var background: Background?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // The identity key lives here and must not reach iCloud or computer backups.
    if var support = try? FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    {
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try? support.setResourceValues(values)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    background = Background(messenger: engineBridge.applicationRegistrar.messenger())
    FlutterMethodChannel(
      name: "zero_link/screen",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { call, result in
      UIApplication.shared.isIdleTimerDisabled = call.arguments as? Bool ?? false
      result(nil)
    }
    FlutterMethodChannel(
      name: "zero_link/sharing",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { call, result in
      switch call.method {
      case "readPicture":
        // Packing a photo takes a while.
        DispatchQueue.global(qos: .userInitiated).async {
          let png = copiedPicture()
          DispatchQueue.main.async { result(png.map(FlutterStandardTypedData.init(bytes:))) }
        }
      case "writePicture":
        guard let png = call.arguments as? FlutterStandardTypedData else { return result(nil) }
        UIPasteboard.general.setData(png.data, forPasteboardType: "public.png")
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// As a PNG. Rust refuses one that is too large.
private func copiedPicture() -> Data? {
  if let png = UIPasteboard.general.data(forPasteboardType: "public.png") { return png }
  guard let picture = UIPasteboard.general.image else { return nil }
  if picture.imageOrientation == .up { return picture.pngData() }
  // A PNG does not say which way is up.
  let format = UIGraphicsImageRendererFormat()
  format.scale = picture.scale
  return UIGraphicsImageRenderer(size: picture.size, format: format).pngData { _ in
    picture.draw(at: .zero)
  }
}
