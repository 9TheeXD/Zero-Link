import AVFoundation
import Flutter
import UserNotifications

/// Keeps the app running while it is linked. iOS suspends an app that is left, and its links with it,
/// unless it plays sound, so this plays silence that mixes with whatever else plays.
final class Background {
  private static let notice = "link", offer = "offer"
  private var stay = false
  private var player: AVAudioPlayer?

  init(messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "zero_link/background", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        if call.method == "ask" {
          UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
        } else if let said = call.arguments as? [String: Any] {
          if call.method == "offer" { self.tellOffer(said) } else { self.update(said) }
        }
        result(nil)
      }
    let center = NotificationCenter.default
    center.addObserver(
      forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
    ) { [weak self] event in
      let kind = event.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
      if kind == AVAudioSession.InterruptionType.ended.rawValue { self?.play() }
    }
    for lost in [
      AVAudioSession.mediaServicesWereResetNotification, UIApplication.didBecomeActiveNotification,
    ] {
      center.addObserver(forName: lost, object: nil, queue: .main) { [weak self] _ in
        self?.player = nil
        self?.play()
      }
    }
  }

  /// Files wait for an answer in the app, or no longer without a title.
  private func tellOffer(_ said: [String: Any]) {
    let center = UNUserNotificationCenter.current()
    guard let title = said["title"] as? String else {
      center.removePendingNotificationRequests(withIdentifiers: [Self.offer])
      center.removeDeliveredNotifications(withIdentifiers: [Self.offer])
      return
    }
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = said["text"] as? String ?? ""
    center.add(UNNotificationRequest(identifier: Self.offer, content: content, trigger: nil))
  }

  private func update(_ said: [String: Any]) {
    let stays = said["stay"] as? Bool ?? false
    if stays != stay {
      stay = stays
      if stay {
        play()
      } else {
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false)
      }
    }
    let center = UNUserNotificationCenter.current()
    guard stay, said["hidden"] as? Bool == true else {
      center.removePendingNotificationRequests(withIdentifiers: [Self.notice])
      center.removeDeliveredNotifications(withIdentifiers: [Self.notice])
      return
    }
    let content = UNMutableNotificationContent()
    content.title = said["title"] as? String ?? ""
    content.body = said["text"] as? String ?? ""
    content.interruptionLevel = .passive
    center.add(UNNotificationRequest(identifier: Self.notice, content: content, trigger: nil))
  }

  /// Fails during a call, for example. The end of that starts it again.
  private func play() {
    guard stay else { return }
    let session = AVAudioSession.sharedInstance()
    // This one plays too, and the microphone needs it.
    if session.category != .playAndRecord {
      try? session.setCategory(.playback, options: .mixWithOthers)
    }
    try? session.setActive(true)
    if player == nil {
      player = try? AVAudioPlayer(data: Self.silence)
      player?.numberOfLoops = -1
    }
    player?.play()
  }

  /// One second as a WAV file, 8000 samples of 16 bits.
  private static let silence: Data = {
    func bytes<T: FixedWidthInteger>(_ number: T) -> Data {
      withUnsafeBytes(of: number.littleEndian) { Data($0) }
    }
    let size: UInt32 = 16_000
    var wav = Data("RIFF".utf8) + bytes(size + 36) + Data("WAVEfmt ".utf8)
    wav += bytes(UInt32(16)) + bytes(UInt16(1)) + bytes(UInt16(1))
    wav += bytes(UInt32(8_000)) + bytes(size) + bytes(UInt16(2)) + bytes(UInt16(16))
    wav += Data("data".utf8) + bytes(size) + Data(count: Int(size))
    return wav
  }()
}
