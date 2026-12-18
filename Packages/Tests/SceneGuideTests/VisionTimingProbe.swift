#if canImport(Vision) && canImport(CoreImage) && canImport(CoreVideo)
    import CoreImage
    import CoreVideo
    import Foundation
    import Vision
    import XCTest

    /// VORÜBERGEHEND: misst die Schritte der Analyse einzeln, um den Engpass zu finden.
    /// Wird vor dem Merge wieder entfernt.
    final class VisionTimingProbe: XCTestCase {
        func testProbe() throws {
            let ctx = CIContext(options: [.cacheIntermediates: false])
            let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
            var timings: [String: [Double]] = [:]
            func time(_ name: String, _ body: () throws -> Void) rethrows {
                let start = Date()
                try body()
                timings[name, default: []].append(Date().timeIntervalSince(start) * 1000)
            }

            func small(_ buffer: CVPixelBuffer, side: CGFloat) -> CGImage {
                let full = CIImage(cvPixelBuffer: buffer)
                let s = min(1, side / max(full.extent.width, full.extent.height))
                let scaled = full.transformed(by: CGAffineTransform(scaleX: s, y: s))
                return ctx.createCGImage(
                    scaled, from: scaled.extent.integral, format: .RGBA8, colorSpace: srgb)!
            }

            func average(_ image: CIImage, _ rect: CGRect) {
                let f = CIFilter(
                    name: "CIAreaAverage",
                    parameters: [kCIInputImageKey: image, kCIInputExtentKey: CIVector(cgRect: rect)])!
                var px = [Float](repeating: 0, count: 4)
                ctx.render(
                    f.outputImage!, toBitmap: &px, rowBytes: 16,
                    bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBAf, colorSpace: srgb)
            }

            func requests() -> [VNRequest] {
                [
                    VNGenerateAttentionBasedSaliencyImageRequest(),
                    VNGenerateObjectnessBasedSaliencyImageRequest(),
                    VNDetectFaceRectanglesRequest(), VNDetectHorizonRequest(),
                    VNClassifyImageRequest(),
                ]
            }

            // Aufwärmen.
            let warm = small(try VisionAnalyzerTests.render(VisionAnalyzerTests.scenes[0], orientation: .up), side: 512)
            try? VNImageRequestHandler(cgImage: warm, options: [:]).perform(requests())

            for scene in VisionAnalyzerTests.scenes {
                let buffer = try VisionAnalyzerTests.render(scene, orientation: .up)
                var img512: CGImage!
                time("render512") { img512 = small(buffer, side: 512) }
                let img384 = small(buffer, side: 384)
                let img256 = small(buffer, side: 256)

                for (i, request) in requests().enumerated() {
                    let names = ["attention", "objectness", "faces", "horizon", "classify"]
                    time("solo512 \(names[i])") {
                        try? VNImageRequestHandler(cgImage: img512, options: [:]).perform([request])
                    }
                }
                time("all512") { try? VNImageRequestHandler(cgImage: img512, options: [:]).perform(requests()) }
                time("all384") { try? VNImageRequestHandler(cgImage: img384, options: [:]).perform(requests()) }
                time("all256") { try? VNImageRequestHandler(cgImage: img256, options: [:]).perform(requests()) }
                time("parallel512") {
                    let reqs = requests()
                    DispatchQueue.concurrentPerform(iterations: reqs.count) { i in
                        try? VNImageRequestHandler(cgImage: img512, options: [:]).perform([reqs[i]])
                    }
                }
                time("lightCI") {
                    let image = CIImage(cgImage: img512)
                    let s = min(1, 256 / max(image.extent.width, image.extent.height))
                    let sm = image.transformed(by: CGAffineTransform(scaleX: s, y: s))
                    average(sm, sm.extent)
                    average(sm, sm.extent.insetBy(dx: sm.extent.width / 4, dy: sm.extent.height / 4))
                }
            }

            // Runde 2: wiederverwendete Anfragen und Recheneinheiten.
            let reused = requests()
            let cpuReqs = requests()
            let gpuReqs = requests()
            var deviceInfo: [String] = []
            if #available(macOS 14, iOS 17, *) {
                for (index, request) in cpuReqs.enumerated() {
                    if let devices = try? request.supportedComputeStageDevices() {
                        for (stage, list) in devices {
                            deviceInfo.append("\(index) \(stage.rawValue): \(list.map { "\($0)" })")
                            if let cpu = list.first(where: { "\($0)".contains("CPU") }) {
                                cpuReqs[index].setComputeDevice(cpu, for: stage)
                            }
                            if let gpu = list.first(where: { "\($0)".contains("GPU") }) {
                                gpuReqs[index].setComputeDevice(gpu, for: stage)
                            }
                        }
                    }
                }
            }
            print(deviceInfo.map { "PROBE-DEV \($0)" }.joined(separator: "\n"))
            let warm2 = small(try VisionAnalyzerTests.render(VisionAnalyzerTests.scenes[1], orientation: .up), side: 512)
            for set in [reused, cpuReqs, gpuReqs] {
                try? VNImageRequestHandler(cgImage: warm2, options: [:]).perform(set)
            }
            for scene in VisionAnalyzerTests.scenes {
                let img = small(try VisionAnalyzerTests.render(scene, orientation: .up), side: 512)
                time("r2 fresh") { try? VNImageRequestHandler(cgImage: img, options: [:]).perform(requests()) }
                time("r2 reused") { try? VNImageRequestHandler(cgImage: img, options: [:]).perform(reused) }
                time("r2 reusedCPU") { try? VNImageRequestHandler(cgImage: img, options: [:]).perform(cpuReqs) }
                time("r2 reusedGPU") { try? VNImageRequestHandler(cgImage: img, options: [:]).perform(gpuReqs) }
                time("r2 noHorizon") {
                    try? VNImageRequestHandler(cgImage: img, options: [:]).perform(Array(reused.prefix(3)) + [reused[4]])
                }
            }

            let lines = timings.keys.sorted().map { key -> String in
                let v = timings[key]!.sorted()
                return String(
                    format: "PROBE %-24@ median %6.1f  max %6.1f ms", key as NSString, v[v.count / 2],
                    v.last!)
            }
            print(lines.joined(separator: "\n"))
        }
    }
#endif
