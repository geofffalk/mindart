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
    // story videos (Inner Lands' sharing)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "StoryVideo") {
      StoryVideoChannel.register(with: registrar)
    }
  }
}

/// Story videos: the app paints every frame and hands them over as RGBA;
/// this encodes them to an H.264 MP4, with the story's music (16-bit PCM,
/// made by the app) as AAC. Channel "innerlands/story_video": start {path,
/// width, height, fps, bitrate, pcm?, sampleRate, channels}, frame {rgba},
/// finish -> path, cancel.
class StoryVideoChannel: NSObject, FlutterPlugin {
  private let queue = DispatchQueue(label: "story_video")
  private var encoder: StoryVideoEncoder?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "innerlands/story_video", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(StoryVideoChannel(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    queue.async {
      do {
        var reply: Any? = nil
        switch call.method {
        case "start":
          self.encoder?.cancel()
          self.encoder = try StoryVideoEncoder(
            path: args["path"] as! String,
            width: args["width"] as! Int,
            height: args["height"] as! Int,
            fps: args["fps"] as! Int,
            bitrate: args["bitrate"] as! Int,
            pcm: (args["pcm"] as? FlutterStandardTypedData)?.data,
            sampleRate: args["sampleRate"] as? Int ?? 44100,
            channels: args["channels"] as? Int ?? 2)
        case "frame":
          guard let encoder = self.encoder, let rgba = args["rgba"] as? FlutterStandardTypedData else {
            throw StoryVideoError.notStarted
          }
          try encoder.addFrame(rgba.data)
        case "finish":
          guard let encoder = self.encoder else { throw StoryVideoError.notStarted }
          reply = try encoder.finish()
          self.encoder = nil
        case "cancel":
          self.encoder?.cancel()
          self.encoder = nil
        default:
          DispatchQueue.main.async { result(FlutterMethodNotImplemented) }
          return
        }
        DispatchQueue.main.async { result(reply) }
      } catch {
        self.encoder?.cancel()
        self.encoder = nil
        DispatchQueue.main.async {
          result(FlutterError(code: "encode", message: "\(error)", details: nil))
        }
      }
    }
  }
}

enum StoryVideoError: Error {
  case notStarted
  case writer(String)
}

class StoryVideoEncoder {
  private let url: URL
  private let width: Int
  private let height: Int
  private let fps: Int32
  private let writer: AVAssetWriter
  private let videoInput: AVAssetWriterInput
  private let adaptor: AVAssetWriterInputPixelBufferAdaptor
  private var audioInput: AVAssetWriterInput?
  private var audioFormat: CMAudioFormatDescription?
  private let pcm: Data
  private let sampleRate: Int
  private let channels: Int
  private var audioFrame = 0  // next PCM frame to write
  private var frames: Int64 = 0

  init(path: String, width: Int, height: Int, fps: Int, bitrate: Int, pcm: Data?,
       sampleRate: Int, channels: Int) throws {
    url = URL(fileURLWithPath: path)
    try? FileManager.default.removeItem(at: url)
    self.width = width
    self.height = height
    self.fps = Int32(fps)
    self.pcm = pcm ?? Data()
    self.sampleRate = sampleRate
    self.channels = channels
    writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: width,
      AVVideoHeightKey: height,
      AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: bitrate,
        AVVideoMaxKeyFrameIntervalKey: fps,
        AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
      ],
    ])
    videoInput.expectsMediaDataInRealTime = false
    adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoInput, sourcePixelBufferAttributes: [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey as String: width,
      kCVPixelBufferHeightKey as String: height,
    ])
    writer.add(videoInput)
    if !self.pcm.isEmpty {
      var asbd = AudioStreamBasicDescription(
        mSampleRate: Float64(sampleRate), mFormatID: kAudioFormatLinearPCM,
        mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
        mBytesPerPacket: UInt32(2 * channels), mFramesPerPacket: 1,
        mBytesPerFrame: UInt32(2 * channels), mChannelsPerFrame: UInt32(channels),
        mBitsPerChannel: 16, mReserved: 0)
      CMAudioFormatDescriptionCreate(
        allocator: kCFAllocatorDefault, asbd: &asbd, layoutSize: 0, layout: nil,
        magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &audioFormat)
      let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
        AVFormatIDKey: kAudioFormatMPEG4AAC,
        AVSampleRateKey: sampleRate,
        AVNumberOfChannelsKey: channels,
        AVEncoderBitRateKey: 128_000,
      ])
      input.expectsMediaDataInRealTime = false
      writer.add(input)
      audioInput = input
    }
    guard writer.startWriting() else {
      throw StoryVideoError.writer(writer.error?.localizedDescription ?? "can't start")
    }
    writer.startSession(atSourceTime: .zero)
  }

  func addFrame(_ rgba: Data) throws {
    // music up to half a second ahead of the picture (kept interleaved)
    writeAudio(upTo: Double(frames) / Double(fps) + 0.5)
    while !videoInput.isReadyForMoreMediaData {
      if writer.status == .failed { throw StoryVideoError.writer(writer.error?.localizedDescription ?? "failed") }
      writeAudio(upTo: Double(frames) / Double(fps) + 0.5)
      Thread.sleep(forTimeInterval: 0.002)
    }
    guard let pool = adaptor.pixelBufferPool else { throw StoryVideoError.writer("no pixel buffer pool") }
    var buffer: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
    guard let pixels = buffer else { throw StoryVideoError.writer("no pixel buffer") }
    CVPixelBufferLockBaseAddress(pixels, [])
    rgba.withUnsafeBytes { (src: UnsafeRawBufferPointer) in
      var from = vImage_Buffer(
        data: UnsafeMutableRawPointer(mutating: src.baseAddress!), height: vImagePixelCount(height),
        width: vImagePixelCount(width), rowBytes: width * 4)
      var to = vImage_Buffer(
        data: CVPixelBufferGetBaseAddress(pixels), height: vImagePixelCount(height),
        width: vImagePixelCount(width), rowBytes: CVPixelBufferGetBytesPerRow(pixels))
      let map: [UInt8] = [2, 1, 0, 3]  // RGBA -> BGRA
      vImagePermuteChannels_ARGB8888(&from, &to, map, vImage_Flags(kvImageNoFlags))
    }
    CVPixelBufferUnlockBaseAddress(pixels, [])
    if !adaptor.append(pixels, withPresentationTime: CMTime(value: frames, timescale: fps)) {
      throw StoryVideoError.writer(writer.error?.localizedDescription ?? "append failed")
    }
    frames += 1
  }

  /// Appends the music up to [seconds] in, as far as the writer will take it now.
  private func writeAudio(upTo seconds: Double) {
    guard let input = audioInput, let format = audioFormat else { return }
    let frameBytes = 2 * channels
    let total = pcm.count / frameBytes
    let until = min(total, Int(seconds * Double(sampleRate)))
    while audioFrame < until && input.isReadyForMoreMediaData {
      let count = min(4096, until - audioFrame)
      let length = count * frameBytes
      var block: CMBlockBuffer?
      CMBlockBufferCreateWithMemoryBlock(
        allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: length,
        blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0,
        dataLength: length, flags: 0, blockBufferOut: &block)
      guard let data = block else { return }
      pcm.withUnsafeBytes { (src: UnsafeRawBufferPointer) in
        _ = CMBlockBufferReplaceDataBytes(
          with: src.baseAddress! + audioFrame * frameBytes, blockBuffer: data,
          offsetIntoDestination: 0, dataLength: length)
      }
      var sample: CMSampleBuffer?
      CMAudioSampleBufferCreateReadyWithPacketDescriptions(
        allocator: kCFAllocatorDefault, dataBuffer: data, formatDescription: format,
        sampleCount: count, presentationTimeStamp: CMTime(value: CMTimeValue(audioFrame), timescale: CMTimeScale(sampleRate)),
        packetDescriptions: nil, sampleBufferOut: &sample)
      guard let s = sample, input.append(s) else { return }
      audioFrame += count
    }
  }

  func finish() throws -> String {
    let end = Double(frames) / Double(fps)
    videoInput.markAsFinished()
    if let input = audioInput {
      let frameBytes = 2 * channels
      let until = min(pcm.count / frameBytes, Int(end * Double(sampleRate)))
      while audioFrame < until {
        if writer.status == .failed { break }
        if !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.002); continue }
        writeAudio(upTo: end)
      }
      input.markAsFinished()
    }
    writer.endSession(atSourceTime: CMTime(value: frames, timescale: fps))
    let done = DispatchSemaphore(value: 0)
    writer.finishWriting { done.signal() }
    done.wait()
    if writer.status != .completed {
      throw StoryVideoError.writer(writer.error?.localizedDescription ?? "didn't finish")
    }
    return url.path
  }

  func cancel() {
    writer.cancelWriting()
    try? FileManager.default.removeItem(at: url)
  }
}
