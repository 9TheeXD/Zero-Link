import Foundation
import VideoToolbox

/// H.264 of one size.
final class Encoder {
  private let width: Int
  private let height: Int
  private let turns: Int
  private let session: VTCompressionSession
  /// A `Painter`, which iOS 15 cannot have.
  private let painter: AnyObject?

  init?(_ width: Int, _ height: Int, _ turns: Int, rate: Int, bits: Int) {
    var made: VTCompressionSession?
    // The encoder of video calls: nothing waits in it. Older devices have only the usual one.
    let quick = [kVTVideoEncoderSpecification_EnableLowLatencyRateControl: true] as CFDictionary
    for specification in [quick, nil] where made == nil {
      VTCompressionSessionCreate(
        allocator: nil, width: Int32(width), height: Int32(height),
        codecType: kCMVideoCodecType_H264, encoderSpecification: specification,
        imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil,
        compressionSessionOut: &made)
    }
    guard let session = made else { return nil }
    self.session = session
    (self.width, self.height, self.turns) = (width, height, turns)
    if #available(iOS 16.0, *) {
      painter = Painter(width, height, turns)
    } else {
      painter = nil
    }
    let settings: [CFString: CFTypeRef] = [
      kVTCompressionPropertyKey_RealTime: kCFBooleanTrue!,
      kVTCompressionPropertyKey_AllowFrameReordering: kCFBooleanFalse!,
      kVTCompressionPropertyKey_ProfileLevel: kVTProfileLevel_H264_High_AutoLevel,
      kVTCompressionPropertyKey_ExpectedFrameRate: rate as CFNumber,
      // The viewer asks when it needs one.
      kVTCompressionPropertyKey_MaxKeyFrameInterval: rate * 600 as CFNumber,
      kVTCompressionPropertyKey_YCbCrMatrix: kCVImageBufferYCbCrMatrix_ITU_R_709_2,
    ]
    for (key, value) in settings {
      VTSessionSetProperty(session, key: key, value: value)
    }
    set(bits: bits)
    VTCompressionSessionPrepareToEncodeFrames(session)
  }

  deinit { VTCompressionSessionInvalidate(session) }

  func fits(_ width: Int, _ height: Int, _ turns: Int) -> Bool {
    (width, height, turns) == (self.width, self.height, self.turns)
  }

  func set(bits: Int) {
    VTSessionSetProperty(
      session, key: kVTCompressionPropertyKey_AverageBitRate, value: bits as CFNumber)
  }

  /// `done` gets NAL units, each after its size, or nil when the encoder skipped the picture. It is
  /// not called when this returns false.
  func encode(
    _ pixels: CVPixelBuffer, keyframe: Bool, done: @escaping (OSStatus, Data?) -> Void
  ) -> Bool {
    var picture = pixels
    if #available(iOS 16.0, *), let painter = painter as? Painter {
      picture = painter.paint(pixels) ?? pixels
    }
    let options = [kVTEncodeFrameOptionKey_ForceKeyFrame: keyframe] as CFDictionary
    // Not the time of the picture, because a still one comes more than once.
    let now = CMClockGetTime(CMClockGetHostTimeClock())
    let status = VTCompressionSessionEncodeFrame(
      session, imageBuffer: picture, presentationTimeStamp: now, duration: .invalid,
      frameProperties: options, infoFlagsOut: nil
    ) { status, _, sample in
      done(status, status == noErr ? sample.flatMap(Self.units) : nil)
    }
    return status == noErr
  }

  private static func units(_ sample: CMSampleBuffer) -> Data? {
    guard let block = CMSampleBufferGetDataBuffer(sample),
      let format = CMSampleBufferGetFormatDescription(sample)
    else { return nil }
    let attachments =
      CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
      as? [[CFString: Any]]
    let depends = attachments?.first?[kCMSampleAttachmentKey_NotSync] as? Bool ?? false
    var units = Data()
    // SPS and PPS.
    for index in 0..<(depends ? 0 : 2) {
      var start: UnsafePointer<UInt8>?
      var size = 0
      let status = CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
        format, parameterSetIndex: index, parameterSetPointerOut: &start,
        parameterSetSizeOut: &size, parameterSetCountOut: nil, nalUnitHeaderLengthOut: nil)
      guard status == noErr, let bytes = start else { return nil }
      units += withUnsafeBytes(of: UInt32(size).bigEndian) { Data($0) }
      units.append(bytes, count: size)
    }
    let size = CMBlockBufferGetDataLength(block)
    guard size > 0 else { return nil }
    var body = Data(count: size)
    let status = body.withUnsafeMutableBytes {
      CMBlockBufferCopyDataBytes(
        block, atOffset: 0, dataLength: size, destination: $0.baseAddress!)
    }
    return status == noErr ? units + body : nil
  }
}

/// Scales and turns pictures on the GPU, and gives them the colours that every viewer expects:
/// BT.709 of limited range, where iOS has full range.
@available(iOS 16.0, *)
private final class Painter {
  private let transfer: VTPixelTransferSession
  private let rotation: VTPixelRotationSession
  private let lying: CVPixelBufferPool
  /// None when nothing has to be turned.
  private let upright: CVPixelBufferPool?

  init?(_ width: Int, _ height: Int, _ turns: Int) {
    var transfers: VTPixelTransferSession?
    var rotates: VTPixelRotationSession?
    VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &transfers)
    VTPixelRotationSessionCreate(nil, &rotates)
    let across = turns % 2 == 1
    guard let transfer = transfers, let rotation = rotates,
      let lying = Self.pool(across ? height : width, across ? width : height)
    else { return nil }
    (self.transfer, self.rotation, self.lying) = (transfer, rotation, lying)
    upright = turns == 0 ? nil : Self.pool(width, height)
    let colours = [
      kVTPixelTransferPropertyKey_DestinationColorPrimaries: kCVImageBufferColorPrimaries_ITU_R_709_2,
      kVTPixelTransferPropertyKey_DestinationTransferFunction:
        kCVImageBufferTransferFunction_ITU_R_709_2,
      kVTPixelTransferPropertyKey_DestinationYCbCrMatrix: kCVImageBufferYCbCrMatrix_ITU_R_709_2,
    ]
    for (key, value) in colours {
      VTSessionSetProperty(transfer, key: key, value: value)
    }
    let turn = [kVTRotation_0, kVTRotation_CW90, kVTRotation_180, kVTRotation_CCW90][turns]
    VTSessionSetProperty(rotation, key: kVTPixelRotationPropertyKey_Rotation, value: turn)
  }

  func paint(_ pixels: CVPixelBuffer) -> CVPixelBuffer? {
    guard let scaled = Self.next(lying),
      VTPixelTransferSessionTransferImage(transfer, from: pixels, to: scaled) == noErr
    else { return nil }
    guard let upright = upright else { return scaled }
    guard let turned = Self.next(upright),
      VTPixelRotationSessionRotateImage(rotation, scaled, turned) == noErr
    else { return nil }
    return turned
  }

  private static func pool(_ width: Int, _ height: Int) -> CVPixelBufferPool? {
    let attributes: [CFString: Any] = [
      kCVPixelBufferWidthKey: width,
      kCVPixelBufferHeightKey: height,
      kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
      kCVPixelBufferIOSurfacePropertiesKey: [CFString: Any](),
    ]
    var pool: CVPixelBufferPool?
    CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
    return pool
  }

  private static func next(_ pool: CVPixelBufferPool) -> CVPixelBuffer? {
    var pixels: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixels)
    return pixels
  }
}
