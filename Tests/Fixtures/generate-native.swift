// macOS alternative to generate.sh; no third-party tools. Same 12-second scene.
import AVFoundation
import CoreGraphics
import Foundation

let destination = CommandLine.arguments.dropFirst().first ?? "Packages/Features/CameraFeature/Resources/guidance.mp4"
let url = URL(fileURLWithPath: destination)
let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
let width = 360, height = 480
let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height
])
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
    kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
    kCVPixelBufferCGImageCompatibilityKey as String: true,
    kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
])
writer.add(input)
guard writer.startWriting() else { fatalError("Cannot start writer") }
writer.startSession(atSourceTime: .zero)
for index in 0..<360 {
    while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.002) }
    var buffer: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
    let pixel = buffer!
    CVPixelBufferLockBaseAddress(pixel, [])
    let context = CGContext(data: CVPixelBufferGetBaseAddress(pixel), width: width, height: height,
                            bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pixel),
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue)!
    context.setFillColor(CGColor(red: 0.09, green: 0.153, blue: 0.216, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    context.setStrokeColor(CGColor(gray: 1, alpha: 0.12)); context.setLineWidth(1)
    for x in stride(from: 0, through: width, by: 60) {
        context.move(to: CGPoint(x: x, y: 0)); context.addLine(to: CGPoint(x: x, y: height))
    }
    for y in stride(from: 0, through: height, by: 60) {
        context.move(to: CGPoint(x: 0, y: y)); context.addLine(to: CGPoint(x: width, y: y))
    }
    context.strokePath()
    let t = Double(index) / 30
    let x: Double
    if t < 3 { x = 270 - 42 * t }
    else if t < 5 { x = 144 }
    else if t < 6 { x = 144 + 216 * (t - 5) }
    else if t < 8 { x = 360 }
    else { x = max(144, 360 - 216 * (t - 8)) }
    context.setFillColor(CGColor(red: 1, green: 0.749, blue: 0.278, alpha: 1))
    context.fill(CGRect(x: x, y: 204, width: 72, height: 72))
    context.setStrokeColor(CGColor(red: 0.145, green: 0.192, blue: 0.278, alpha: 1))
    context.setLineWidth(3); context.stroke(CGRect(x: x + 6, y: 210, width: 60, height: 60))
    context.setFillColor(CGColor(gray: 1, alpha: 1)); context.fill(CGRect(x: x + 16, y: 226, width: 14, height: 14))
    CVPixelBufferUnlockBaseAddress(pixel, [])
    guard adaptor.append(pixel, withPresentationTime: CMTime(value: Int64(index), timescale: 30)) else {
        fatalError("Frame write failed: \(String(describing: writer.error))")
    }
}
input.markAsFinished()
let semaphore = DispatchSemaphore(value: 0)
writer.finishWriting { semaphore.signal() }
semaphore.wait()
guard writer.status == .completed else { fatalError("Movie write failed") }
print(destination)
