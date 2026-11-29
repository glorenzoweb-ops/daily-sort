import AVFoundation
import Accelerate
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "CloudSync") {
      CloudSync.register(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "Taps") {
      Taps.register(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "Clip") {
      Clip.register(messenger: registrar.messenger())
    }
  }
}

/// Haptics with feedback generators made once, kept prepared and reused
/// (see lib/services/feedback.dart). Flutter's built-in HapticFeedback makes
/// a new generator for every tap, which wakes the Taptic Engine from cold
/// each time: on iPhone that briefly stalls the app and, because the engine
/// shares the audio hardware, cracks the sound.
enum Taps {
  static let light = UIImpactFeedbackGenerator(style: .light)
  static let medium = UIImpactFeedbackGenerator(style: .medium)
  static let heavy = UIImpactFeedbackGenerator(style: .heavy)
  static let selection = UISelectionFeedbackGenerator()
  static let notice = UINotificationFeedbackGenerator()

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "daily_sort/taps", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let start = CACurrentMediaTime()
      switch call.method {
      case "light": light.impactOccurred(); light.prepare()
      case "medium": medium.impactOccurred(); medium.prepare()
      case "heavy": heavy.impactOccurred(); heavy.prepare()
      case "selection": selection.selectionChanged(); selection.prepare()
      case "success": notice.notificationOccurred(.success); notice.prepare()
      case "prepare":
        light.prepare(); medium.prepare(); heavy.prepare(); selection.prepare(); notice.prepare()
      default:
        result(FlutterMethodNotImplemented)
        return
      }
      // How long the tap took here, for the in-app timing panel.
      result(Int((CACurrentMediaTime() - start) * 1_000_000))
    }
  }
}

/// Streak and stats in iCloud key-value storage (see lib/services/cloud_sync.dart).
/// Without the iCloud capability the store stays local to this phone.
enum CloudSync {
  static let key = "backup"

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "daily_sort/cloud", binaryMessenger: messenger)
    let store = NSUbiquitousKeyValueStore.default
    store.synchronize()
    channel.setMethodCallHandler { call, result in
      let start = CACurrentMediaTime()
      switch call.method {
      case "get":
        result(store.string(forKey: key))
      case "set":
        if let code = call.arguments as? String {
          store.set(code, forKey: key)
          store.synchronize()
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// Encodes the solve clip (see lib/services/clip.dart): Dart sends the song
/// once as 16-bit mono PCM, then one message per video frame, either new RGBA
/// pixels or "repeat" for the same picture. Writes an H.264 + AAC .mp4 in the
/// temp folder and returns its path.
enum Clip {
  static let queue = DispatchQueue(label: "daily_sort.clip")
  static var writer: AVAssetWriter?
  static var video: AVAssetWriterInput?
  static var audio: AVAssetWriterInput?
  static var adaptor: AVAssetWriterInputPixelBufferAdaptor?
  static var last: CVPixelBuffer?
  static var pcm = Data()
  static var pcmSent = 0
  static var rate = 44100
  static var fps: Int32 = 24
  static var frame: Int64 = 0
  static var width = 720
  static var height = 1280

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "daily_sort/clip", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let args = call.arguments
      queue.async {
        let reply: Any?
        do {
          switch call.method {
          case "start": reply = try start(args as? [String: Any] ?? [:])
          case "frame": reply = try addFrame((args as? FlutterStandardTypedData)?.data)
          case "repeat": reply = try addFrame(nil)
          case "finish": reply = finish()
          case "cancel": cancel(); reply = nil
          default: reply = FlutterMethodNotImplemented
          }
        } catch {
          cancel()
          reply = FlutterError(code: "clip", message: "\(error)", details: nil)
        }
        DispatchQueue.main.async { result(reply) }
      }
    }
  }

  struct ClipError: Error { let reason: String }

  static func start(_ a: [String: Any]) throws -> Any? {
    cancel()
    width = a["width"] as? Int ?? 720
    height = a["height"] as? Int ?? 1280
    fps = Int32(a["fps"] as? Int ?? 24)
    rate = a["sampleRate"] as? Int ?? 44100
    pcm = (a["audio"] as? FlutterStandardTypedData)?.data ?? Data()
    pcmSent = 0
    frame = 0
    last = nil
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("daily-sort-solve.mp4")
    try? FileManager.default.removeItem(at: url)
    let w = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let v = AVAssetWriterInput(mediaType: .video, outputSettings: [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: width,
      AVVideoHeightKey: height,
      AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 3_000_000],
    ])
    v.expectsMediaDataInRealTime = false
    let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: v, sourcePixelBufferAttributes: [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey as String: width,
      kCVPixelBufferHeightKey as String: height,
    ])
    let au = AVAssetWriterInput(mediaType: .audio, outputSettings: [
      AVFormatIDKey: kAudioFormatMPEG4AAC,
      AVSampleRateKey: rate,
      AVNumberOfChannelsKey: 1,
      AVEncoderBitRateKey: 96_000,
    ])
    au.expectsMediaDataInRealTime = false
    guard w.canAdd(v), w.canAdd(au) else { throw ClipError(reason: "inputs") }
    w.add(v)
    w.add(au)
    guard w.startWriting() else { throw w.error ?? ClipError(reason: "startWriting") }
    w.startSession(atSourceTime: .zero)
    writer = w
    video = v
    audio = au
    adaptor = ad
    return nil
  }

  static func addFrame(_ rgba: Data?) throws -> Any? {
    guard let w = writer, let v = video, let ad = adaptor else { throw ClipError(reason: "not started") }
    var buffer = last
    if let rgba = rgba {
      buffer = try pixelBuffer(rgba, pool: ad.pixelBufferPool)
      last = buffer
    }
    guard let b = buffer else { throw ClipError(reason: "no picture") }
    let time = CMTime(value: frame, timescale: fps)
    // Keep the sound half a second ahead of the picture, so the writer can
    // interleave the two.
    try sendAudio(upTo: Double(frame) / Double(fps) + 0.5)
    while !v.isReadyForMoreMediaData {
      if w.status != .writing { throw w.error ?? ClipError(reason: "writer stopped") }
      Thread.sleep(forTimeInterval: 0.002)
    }
    guard ad.append(b, withPresentationTime: time) else { throw w.error ?? ClipError(reason: "append") }
    frame += 1
    return nil
  }

  static func pixelBuffer(_ rgba: Data, pool: CVPixelBufferPool?) throws -> CVPixelBuffer {
    var out: CVPixelBuffer?
    if let pool = pool {
      CVPixelBufferPoolCreatePixelBuffer(nil, pool, &out)
    }
    if out == nil {
      CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &out)
    }
    guard let pb = out, rgba.count >= width * height * 4 else { throw ClipError(reason: "buffer") }
    CVPixelBufferLockBaseAddress(pb, [])
    defer { CVPixelBufferUnlockBaseAddress(pb, []) }
    guard let dst = CVPixelBufferGetBaseAddress(pb) else { throw ClipError(reason: "base") }
    var src = rgba
    let error: vImage_Error = src.withUnsafeMutableBytes { raw in
      var s = vImage_Buffer(data: raw.baseAddress, height: vImagePixelCount(height),
                            width: vImagePixelCount(width), rowBytes: width * 4)
      var d = vImage_Buffer(data: dst, height: vImagePixelCount(height),
                            width: vImagePixelCount(width), rowBytes: CVPixelBufferGetBytesPerRow(pb))
      let map: [UInt8] = [2, 1, 0, 3]  // RGBA -> BGRA
      return vImagePermuteChannels_ARGB8888(&s, &d, map, vImage_Flags(kvImageNoFlags))
    }
    guard error == kvImageNoError else { throw ClipError(reason: "convert") }
    return pb
  }

  static func sendAudio(upTo seconds: Double) throws {
    guard let w = writer, let au = audio else { return }
    let total = pcm.count / 2
    let until = seconds.isFinite ? min(total, Int(seconds * Double(rate))) : total
    while pcmSent < until {
      while !au.isReadyForMoreMediaData {
        if w.status != .writing { throw w.error ?? ClipError(reason: "writer stopped") }
        Thread.sleep(forTimeInterval: 0.002)
      }
      let count = min(4096, until - pcmSent)
      let sample = try audioSample(from: pcmSent, count: count)
      guard au.append(sample) else { throw w.error ?? ClipError(reason: "audio") }
      pcmSent += count
    }
  }

  static func audioSample(from start: Int, count: Int) throws -> CMSampleBuffer {
    var asbd = AudioStreamBasicDescription(
      mSampleRate: Float64(rate), mFormatID: kAudioFormatLinearPCM,
      mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
      mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1,
      mBitsPerChannel: 16, mReserved: 0)
    var format: CMAudioFormatDescription?
    CMAudioFormatDescriptionCreate(allocator: kCFAllocatorDefault, asbd: &asbd, layoutSize: 0, layout: nil,
                                   magicCookieSize: 0, magicCookie: nil, extensions: nil,
                                   formatDescriptionOut: &format)
    let bytes = count * 2
    var block: CMBlockBuffer?
    CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: bytes,
                                       blockAllocator: kCFAllocatorDefault, customBlockSource: nil,
                                       offsetToData: 0, dataLength: bytes, flags: 0, blockBufferOut: &block)
    guard let blk = block, let fmt = format else { throw ClipError(reason: "audio buffer") }
    let status = pcm.withUnsafeBytes { raw in
      CMBlockBufferReplaceDataBytes(with: raw.baseAddress!.advanced(by: start * 2), blockBuffer: blk,
                                    offsetIntoDestination: 0, dataLength: bytes)
    }
    guard status == noErr else { throw ClipError(reason: "audio copy") }
    var sample: CMSampleBuffer?
    CMAudioSampleBufferCreateReadyWithPacketDescriptions(
      allocator: kCFAllocatorDefault, dataBuffer: blk, formatDescription: fmt, sampleCount: count,
      presentationTimeStamp: CMTime(value: CMTimeValue(start), timescale: CMTimeScale(rate)),
      packetDescriptions: nil, sampleBufferOut: &sample)
    guard let s = sample else { throw ClipError(reason: "audio sample") }
    return s
  }

  static func finish() -> Any? {
    guard let w = writer, let v = video, let au = audio else { return nil }
    do {
      try sendAudio(upTo: .infinity)
    } catch {
      cancel()
      return nil
    }
    v.markAsFinished()
    au.markAsFinished()
    let end = CMTime(value: frame, timescale: fps)
    w.endSession(atSourceTime: end)
    let done = DispatchSemaphore(value: 0)
    w.finishWriting { done.signal() }
    done.wait()
    let ok = w.status == .completed
    let path = w.outputURL.path
    writer = nil; video = nil; audio = nil; adaptor = nil; last = nil; pcm = Data()
    return ok ? path : nil
  }

  static func cancel() {
    writer?.cancelWriting()
    writer = nil; video = nil; audio = nil; adaptor = nil; last = nil; pcm = Data()
  }
}
