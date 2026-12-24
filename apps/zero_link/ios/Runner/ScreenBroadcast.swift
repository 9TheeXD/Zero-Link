import ReplayKit
import UIKit

/// Lets `crates/core-media/src/ios/broadcast.rs` ask the owner to share the screen, which iOS gives
/// to the extension in `Broadcast` only.
enum ScreenBroadcast {
  /// Nil when the tool that installed the app left it out.
  fileprivate static let extensionId: String? = {
    let place = Bundle.main.builtInPlugInsURL?.appendingPathComponent("Broadcast.appex")
    return place.flatMap { Bundle(url: $0) }?.bundleIdentifier
  }()

  /// False when the screen cannot be shared.
  @MainActor
  static func open() -> Bool {
    guard extensionId != nil, let socket = SharedFolder.socket,
      let frameworks = Bundle.main.privateFrameworksPath,
      let library = dlopen(
        frameworks + "/rust_lib_zero_link.framework/rust_lib_zero_link", RTLD_NOW),
      let symbol = dlsym(library, "zl_broadcast_open")
    else { return false }
    let open = unsafeBitCast(symbol, to: Open.self)
    let size = UIScreen.main.nativeBounds.size
    return open(socket, UInt16(size.width), UInt16(size.height), pick)
  }
}

private typealias Pick = @convention(c) () -> Bool
private typealias Open = @convention(c) (UnsafePointer<CChar>, UInt16, UInt16, Pick) -> Bool

/// Shows the system's dialog. Rust calls it from a thread of its own.
private let pick: Pick = {
  DispatchQueue.main.sync {
    MainActor.assumeIsolated {
      guard UIApplication.shared.applicationState == .active else { return false }
      let picker = RPSystemBroadcastPickerView()
      picker.preferredExtension = ScreenBroadcast.extensionId
      picker.showsMicrophoneButton = false
      let button = picker.subviews.compactMap { $0 as? UIButton }.first
      button?.sendActions(for: .touchUpInside)
      return button != nil
    }
  }
}
