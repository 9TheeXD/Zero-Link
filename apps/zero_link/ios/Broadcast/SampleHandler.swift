import AVFoundation
import ImageIO
import ReplayKit
import VideoToolbox

/// Encodes the screen and what plays, for the app at the other end of a socket: iOS gives both to
/// an extension only. `crates/core-media/src/ios/broadcast.rs` has the messages, and decides when a
/// picture may be encoded. iOS ends this process when it needs more than 50 MB, so at most one
/// picture waits here.
final class SampleHandler: RPBroadcastSampleHandler {
  private enum Said: UInt8 {
    case waits = 1
    case picture, sound
  }

  private struct Picture {
    let pixels: CVPixelBuffer
    /// Quarter turns to the right that make it upright. iOS gives it as the panel is built.
    let turns: Int
    let time: CMTime

    var size: (width: Int, height: Int) {
      let (width, height) = (CVPixelBufferGetWidth(pixels), CVPixelBufferGetHeight(pixels))
      return turns % 2 == 0 ? (width, height) : (height, width)
    }
  }

  /// Everything below is used only there.
  private let work = DispatchQueue(label: "broadcast", qos: .userInteractive)
  private var socket: Int32 = -1
  private var over = false
  private var newest: Picture?
  /// The app knows of `newest` and will ask for it.
  private var offered = false
  private var keyframe = true
  private var maxSize = 1280
  private var rate = 30
  private var bits = 4_000_000
  private var encoder: Encoder?
  private var listens = false
  private var converter: AVAudioConverter?
  private let heard = AVAudioFormat(
    commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 2, interleaved: true)!

  override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
    guard let path = SharedFolder.socket, let socket = Self.open(path) else {
      let thai = Locale.preferredLanguages.first?.hasPrefix("th") == true
      let text =
        thai
        ? "เปิดแอป Zero Link แล้วเชื่อมต่อกับอีกเครื่องก่อน จากนั้นเริ่มใหม่อีกครั้ง"
        : "Open Zero Link and link it to your other device first, then start again."
      let info = [NSLocalizedDescriptionKey: text]
      return finishBroadcastWithError(NSError(domain: "ZeroLink", code: 1, userInfo: info))
    }
    work.sync { self.socket = socket }
    Thread.detachNewThread { [weak self] in
      var message = [UInt8](repeating: 0, count: 13)
      while recv(socket, &message, message.count, MSG_WAITALL) == message.count {
        let numbers = stride(from: 1, to: 13, by: 4).map { at in
          message[at..<at + 4].reduce(0) { $0 << 8 | Int($1) }
        }
        let kind = message[0]
        self?.work.async { self?.obey(kind, numbers) }
      }
      self?.work.async { self?.finish() }
    }
  }

  override func broadcastFinished() {
    work.sync {
      over = true
      shutdown(socket, SHUT_RDWR)
    }
  }

  override func processSampleBuffer(
    _ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType
  ) {
    // iOS skips pictures while this one is not taken, so they never pile up.
    switch sampleBufferType {
    case .video:
      guard let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
      let turns = Self.turns(of: sampleBuffer)
      let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
      work.sync {
        newest = Picture(pixels: pixels, turns: turns, time: time)
        offer()
      }
    case .audioApp: work.sync { hear(sampleBuffer) }
    default: break
    }
  }

  private static func turns(of sample: CMSampleBuffer) -> Int {
    // shortcut: turned sideways, iOS 15 shows its picture lying down; turn it with Metal if iOS 15
    // still matters.
    guard #available(iOS 16.0, *) else { return 0 }
    let key = RPVideoSampleOrientationKey as CFString
    let said = CMGetAttachment(sample, key: key, attachmentModeOut: nil) as? NSNumber
    switch said.flatMap({ CGImagePropertyOrientation(rawValue: $0.uint32Value) }) {
    case .left: return 1
    case .down: return 2
    case .right: return 3
    default: return 0
    }
  }

  private static func open(_ path: String) -> Int32? {
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    let bytes = Array(path.utf8)
    guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
    withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
    let socket = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    guard socket >= 0 else { return nil }
    let size = socklen_t(MemoryLayout<sockaddr_un>.size)
    let result = withUnsafePointer(to: &address) { address in
      address.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        Darwin.connect(socket, $0, size)
      }
    }
    guard result == 0 else {
      close(socket)
      return nil
    }
    var on: Int32 = 1
    setsockopt(socket, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
    // When iOS stopped the app, nobody reads any more.
    var patience = timeval(tv_sec: 10, tv_usec: 0)
    setsockopt(
      socket, SOL_SOCKET, SO_SNDTIMEO, &patience, socklen_t(MemoryLayout<timeval>.size))
    return socket
  }

  /// Ends the broadcast without the message of an error, which `nil` does and Swift does not allow.
  private func finish() {
    guard !over else { return }
    over = true
    shutdown(socket, SHUT_RDWR)
    DispatchQueue.main.async {
      self.perform(#selector(RPBroadcastSampleHandler.finishBroadcastWithError(_:)), with: nil)
    }
  }

  private func send(_ kind: Said, _ data: Data = Data()) {
    guard !over else { return }
    let message = Data([kind.rawValue]) + bigEndian(UInt32(data.count)) + data
    let sent = message.withUnsafeBytes { bytes -> Bool in
      var at = 0
      while at < bytes.count {
        let count = write(socket, bytes.baseAddress! + at, bytes.count - at)
        if count <= 0 { return false }
        at += count
      }
      return true
    }
    if !sent { finish() }
  }

  private func obey(_ kind: UInt8, _ numbers: [Int]) {
    switch kind {
    case 1:
      (maxSize, rate, bits) = (max(numbers[0], 64), max(numbers[1], 1), max(numbers[2], 1))
      encoder = nil
      keyframe = true
      offer()
    case 2: encode()
    case 3:
      keyframe = true
      offer()
    case 4:
      bits = max(numbers[0], 1)
      encoder?.set(bits: bits)
    case 5: listens = numbers[0] == 1
    case 6: finish()
    default: break
    }
  }

  private func offer() {
    guard !offered, let picture = newest else { return }
    offered = true
    let size = picture.size
    send(
      .waits,
      bigEndian(UInt16(size.width)) + bigEndian(UInt16(size.height)) + Data([UInt8(picture.turns)]))
  }

  /// Answers in every case, because the app waits for it.
  private func encode() {
    offered = false
    guard let picture = newest else { return send(.picture) }
    let full = picture.size
    let scale = min(1, Double(maxSize) / Double(max(full.width, full.height)))
    // H.264 has colours for pairs of pixels only.
    let width = max(Int(Double(full.width) * scale) & ~1, 2)
    let height = max(Int(Double(full.height) * scale) & ~1, 2)
    if encoder?.fits(width, height, picture.turns) != true {
      encoder = Encoder(width, height, picture.turns, rate: rate, bits: bits)
      keyframe = true
    }
    guard let encoder = encoder else { return send(.picture) }
    let time = UInt64(max(CMTimeGetSeconds(picture.time), 0) * 1_000_000)
    let header = bigEndian(time) + bigEndian(UInt16(width)) + bigEndian(UInt16(height))
    let started = encoder.encode(picture.pixels, keyframe: keyframe) { [weak self] status, units in
      self?.work.async {
        guard let self = self else { return }
        self.send(.picture, units.map { header + $0 } ?? Data())
        if status != noErr {
          self.encoder = nil
        } else if units == nil {
          // Too much for the bitrate. It may be the last one before the screen goes still.
          self.offer()
        }
      }
    }
    keyframe = false
    if !started {
      self.encoder = nil
      send(.picture)
    }
  }

  private func hear(_ sample: CMSampleBuffer) {
    guard listens, let description = CMSampleBufferGetFormatDescription(sample) else { return }
    let format = AVAudioFormat(cmAudioFormatDescription: description)
    if converter?.inputFormat != format {
      converter = AVAudioConverter(from: format, to: heard)
    }
    let count = CMSampleBufferGetNumSamples(sample)
    let room = Double(count) * heard.sampleRate / max(format.sampleRate, 1) + 64
    guard let converter = converter, count > 0,
      let input = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
      let output = AVAudioPCMBuffer(pcmFormat: heard, frameCapacity: AVAudioFrameCount(room))
    else { return }
    input.frameLength = AVAudioFrameCount(count)
    let copied = CMSampleBufferCopyPCMDataIntoAudioBufferList(
      sample, at: 0, frameCount: Int32(count), into: input.mutableAudioBufferList)
    guard copied == noErr else { return }
    let waiting = NSMutableArray(object: input)
    converter.convert(to: output, error: nil) { _, status in
      let next = waiting.lastObject as? AVAudioBuffer
      waiting.removeAllObjects()
      status.pointee = next == nil ? .noDataNow : .haveData
      return next
    }
    let samples = output.audioBufferList.pointee.mBuffers
    guard let start = samples.mData, output.frameLength > 0 else { return }
    send(.sound, Data(bytes: start, count: Int(output.frameLength) * 8))
  }
}

private func bigEndian<T: FixedWidthInteger>(_ number: T) -> Data {
  withUnsafeBytes(of: number.bigEndian) { Data($0) }
}
