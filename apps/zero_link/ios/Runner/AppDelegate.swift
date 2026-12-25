import AVFoundation
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var background: Background?
  private var folders: Folders?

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
    folders = Folders(messenger: engineBridge.applicationRegistrar.messenger())
    let shares = ScreenBroadcast.open()
    FlutterMethodChannel(
      name: "zero_link/screen",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { call, result in
      if call.method == "shares" { return result(shares) }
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
    FlutterMethodChannel(
      name: "zero_link/checks",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { call, result in
      if call.method == "has" {
        self.has(call.arguments as? String, result)
      } else {
        self.fix(call.arguments as? String) { result(nil) }
      }
    }
  }

  /// What `lib/checks.dart` asks, each thing by its name there.
  private func has(_ name: String?, _ answer: @escaping FlutterResult) {
    switch name {
    case "camera":
      answer(AVCaptureDevice.authorizationStatus(for: .video) == .authorized)
    case "microphone":
      answer(AVCaptureDevice.authorizationStatus(for: .audio) == .authorized)
    case "notifications":
      UNUserNotificationCenter.current().getNotificationSettings { settings in
        DispatchQueue.main.async { answer(settings.authorizationStatus == .authorized) }
      }
    default: answer(nil)
    }
  }

  /// Asks while iOS still lets an app ask, and opens the page of this app in Settings after that.
  private func fix(_ name: String?, _ done: @escaping () -> Void) {
    let open = {
      if let page = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(page)
      }
      done()
    }
    let asked: (Bool, Error?) -> Void = { _, _ in DispatchQueue.main.async(execute: done) }
    switch name {
    case "camera" where AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined:
      AVCaptureDevice.requestAccess(for: .video) { asked($0, nil) }
    case "microphone" where AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined:
      AVCaptureDevice.requestAccess(for: .audio) { asked($0, nil) }
    case "notifications":
      let center = UNUserNotificationCenter.current()
      center.getNotificationSettings { settings in
        if settings.authorizationStatus == .notDetermined {
          center.requestAuthorization(options: [.alert], completionHandler: asked)
        } else {
          DispatchQueue.main.async(execute: open)
        }
      }
    default: open()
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
