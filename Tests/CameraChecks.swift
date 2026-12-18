import AVFoundation

// Feed the same NV12 pipe, camera clock mapping, output layout and encoder arguments
// as the app. No AVCaptureDevice or real microphone is opened by these tests.
@main
struct CameraChecks {
    static func run(_ executable: String, _ args: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.arguments = args
        try process.run()
        process.waitUntilExit()
        precondition(process.terminationStatus == 0)
    }

    static func expect(_ url: URL, media: AVMediaType, seconds: Double, width: Int? = nil) async throws {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.load(.tracks)
        let length = try await asset.load(.duration).seconds
        precondition(tracks.count == 1 && tracks[0].mediaType == media, url.lastPathComponent)
        precondition(abs(length - seconds) < 0.034, "\(url.lastPathComponent) duration \(length)")
        if let width {
            let size = try await tracks[0].load(.naturalSize)
            let fps = try await tracks[0].load(.nominalFrameRate)
            precondition(Int(size.width) == width && abs(fps - 30) < 0.01)
        }
    }

    static func pixelBuffer(_ quality: CameraQuality) throws -> CVPixelBuffer {
        var image: CVPixelBuffer?
        let attributes = [kCVPixelBufferBytesPerRowAlignmentKey: 512] as CFDictionary
        let code = CVPixelBufferCreate(kCFAllocatorDefault, quality.width, quality.height,
                                       kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, attributes, &image)
        guard code == kCVReturnSuccess, let image else { throw CameraFailure.format }
        return image
    }

    static func image(_ quality: CameraQuality) throws -> Data {
        let image = try pixelBuffer(quality)
        CVPixelBufferLockBaseAddress(image, [])
        for plane in 0...1 {
            let base = CVPixelBufferGetBaseAddressOfPlane(image, plane)!
            let stride = CVPixelBufferGetBytesPerRowOfPlane(image, plane)
            for y in 0..<CVPixelBufferGetHeightOfPlane(image, plane) {
                memset(base.advanced(by: y * stride), plane == 0 ? Int32(32 + y % 125) : 128, quality.width)
            }
        }
        CVPixelBufferUnlockBaseAddress(image, [])
        let camera = CameraCapture(id: "synthetic", quality: quality, mirrored: false)
        let bytes = try camera.packed(image)
        precondition(bytes.count == quality.width * quality.height * 3 / 2)
        precondition(bytes[quality.width] == 33 && bytes.last == 128)
        return bytes
    }

    // Two unequal colors, a brighter bottom half, and padded source rows make
    // horizontal flips distinguishable from rotation, byte swaps and stride bugs.
    static func checkMirror(_ quality: CameraQuality, in temp: URL, encoder: String) async throws {
        let image = try pixelBuffer(quality)
        let w = quality.width, h = quality.height
        CVPixelBufferLockBaseAddress(image, [])
        let yBase = CVPixelBufferGetBaseAddressOfPlane(image, 0)!
        let uvBase = CVPixelBufferGetBaseAddressOfPlane(image, 1)!
        let uv = (0..<w).map { i -> UInt8 in
            i < w / 2 ? (i % 2 == 0 ? 90 : 150) : (i % 2 == 0 ? 168 : 104)
        }
        for row in 0..<h {
            let y = yBase.advanced(by: row * CVPixelBufferGetBytesPerRowOfPlane(image, 0))
            memset(y, row < h / 2 ? 48 : 72, w / 2)
            memset(y.advanced(by: w / 2), row < h / 2 ? 160 : 184, w / 2)
            if row < h / 2 {
                let dst = uvBase.advanced(by: row * CVPixelBufferGetBytesPerRowOfPlane(image, 1))
                uv.withUnsafeBytes { dst.copyMemory(from: $0.baseAddress!, byteCount: w) }
            }
        }
        CVPixelBufferUnlockBaseAddress(image, [])

        let camera = CameraCapture(id: "synthetic", quality: quality, mirrored: false)
        let original = try camera.packed(image)
        camera.isMirrored = true
        let flipped = try camera.packed(image)
        precondition(flipped[0] == 160 && flipped[w - 1] == 48 && flipped[w * h - 1] == 72)
        precondition(Array(flipped[(w*h)..<(w*h+2)]) == [168, 104] && Array(flipped.suffix(2)) == [90, 150])
        camera.isMirrored = false
        let restored = try camera.packed(image)
        precondition(restored == original)

        // Keep one writer open across both switches, then decode the actual MP4.
        let url = temp.appendingPathComponent("mirror-" + quality.rawValue + ".mp4")
        let writer = try CameraWriter(encoder: encoder, output: url, quality: quality, seconds: nil)
        try writer.setOrigin(500)
        for frame in 0..<18 {
            camera.isMirrored = (6..<12).contains(frame)
            try writer.append(camera.packed(image), at: 500 + Double(frame) / 30)
        }
        precondition(writer.finish(screenFrames: 18))
        try await expect(url, media: .video, seconds: 0.6, width: w)
        let asset = AVURLAsset(url: url)
        let track = try await asset.loadTracks(withMediaType: .video)[0]
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        ])
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? CameraFailure.encoder }
        var count = 0
        while let sample = output.copyNextSampleBuffer(), let decoded = sample.imageBuffer {
            let bytes = try camera.packed(decoded)
            let expected = (6..<12).contains(count) ? flipped : original
            let offset = w * h + w / 4
            for i in [w/4, 3*w/4, w*h-w/4, offset, offset+1, offset+w/2, offset+w/2+1] {
                precondition(abs(Int(bytes[i]) - Int(expected[i])) < 8, "Wrong mirror direction or chroma")
            }
            precondition(abs(sample.presentationTimeStamp.seconds - Double(count)/30) < 0.001)
            count += 1
        }
        precondition(count == 18 && reader.status == .completed)
        print(quality.rawValue, "camera mirror off/on/off, chroma, timing and decoded frames OK")
    }

    static func main() async throws {
        let temp = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let encoder = CommandLine.arguments[2]
        let mirrorFolder = temp.appendingPathComponent("mirror", isDirectory: true)
        try FileManager.default.createDirectory(at: mirrorFolder, withIntermediateDirectories: false)
        for quality in CameraQuality.allCases {
            try await checkMirror(quality, in: mirrorFolder, encoder: encoder)
        }
        let plain = TakeFiles(destination: Capture.destination(in: temp), separate: false)
        precondition(plain.directory == nil && plain.camera == nil && plain.microphone == nil)
        precondition(HeatAdvice(.nominal, hdCamera: true).hint.isEmpty)
        precondition(HeatAdvice(.fair, hdCamera: true).hint.contains("720p"))
        precondition(HeatAdvice(.serious, hdCamera: false).urgent)
        precondition(HeatAdvice(.critical, hdCamera: true).urgent)
        var clock = CameraTimeline(origin: 700)
        for i in 0..<54_000 where i % 97 != 2 {
            _ = try clock.frames(through: 700 + Double(i) / 30.0 + (i.isMultiple(of: 2) ? -0.006 : 0.006))
        }
        precondition(clock.written == 54_000 && clock.repeats > 500)
        do {
            _ = try clock.frames(through: 2600)
            fatalError("Should detect a stalled camera")
        } catch CameraFailure.timing {}
        print("Thermal advice, default layout and 30-minute synthetic timestamps OK")

        // AVFoundation can return one frame less than -t requests. Even if audio takes
        // longer to finish, trim the pending camera tail to the actual screen count.
        let shortFolder = temp.appendingPathComponent("short", isDirectory: true)
        try FileManager.default.createDirectory(at: shortFolder, withIntermediateDirectories: false)
        let shortURL = shortFolder.appendingPathComponent("camera.mp4")
        let short = try CameraWriter(encoder: encoder, output: shortURL, quality: .light, seconds: 2)
        let sample = try image(.light)
        try short.setOrigin(800)
        for index in 0..<75 { try short.append(sample, at: 800 + Double(index) / 30) }
        precondition(short.finish(screenFrames: 59))
        precondition(short.timeline?.written == 59)
        try await expect(shortURL, media: .video, seconds: 59.0 / 30, width: 1280)
        print("Timed capture with one fewer screen frame OK")

        for (mode, quality) in [("three", CameraQuality.light), ("four", .hd), ("disconnect", .light)] {
            let take = TakeFiles(destination: temp.appendingPathComponent(mode + ".mp4"), separate: true)
            try take.create()
            do {
                try take.create()
                fatalError("Never reuse a take directory")
            } catch {}
            let output = take.camera!
            let files = AudioFiles(movie: take.screen, separate: true)
            precondition(take.microphone == files.microphone)
            let writer = try CameraWriter(encoder: encoder, output: output, quality: quality, seconds: 2)
            var buffer = try image(quality)
            let interrupted = mode == "disconnect"
            for index in -2..<(interrupted ? 24 : 64) where index != 11 {
                if index == 6 { try writer.setOrigin(800) }
                buffer[0] = UInt8(index + 8)
                try writer.append(buffer, at: 800 + Double(index)/30.0)
            }
            let saved = writer.finish(screenFrames: interrupted ? nil : 60, interrupted: interrupted)
            precondition(saved == !interrupted, "Camera writer failed")
            precondition(writer.finish(screenFrames: 60) == saved)
            precondition(writer.timeline?.repeats == 1)
            let input = "testsrc2=duration=3:size=640x360:rate=30,format=nv12[out0];" +
                "sine=frequency=510:duration=3:sample_rate=48000[out1]"
            let args = Capture.arguments(for: take.screen, seconds: 2, source: ["-f","lavfi","-i",input],
                                         microphone: take.microphone)
            precondition(args.filter { $0 == "-t" }.count == 2)
            try run(encoder, args)
            try await expect(take.screen, media: .video, seconds: 2, width: 640)
            try await expect(output, media: .video, seconds: interrupted ? 0.8 : 2, width: quality.width)
            try await expect(files.microphone, media: .audio, seconds: 2)
            var names = Set(["screen.mp4", "camera.mp4", "mic.m4a"])
            if mode != "three" {
                try run(encoder, ["-loglevel","error","-f","lavfi","-i","sine=frequency=920:sample_rate=48000:duration=2",
                                  "-ac","2","-c:a","aac",files.raw.path])
                let original = try Data(contentsOf: take.screen)
                do {
                    try await files.mix(encoder: "/usr/bin/false", offset: 0.1)
                    fatalError("Expected failed audio export")
                } catch AudioError.mixFailed {}
                precondition(FileManager.default.fileExists(atPath: files.raw.path))
                try await files.mix(encoder: encoder, offset: interrupted ? -0.125 : 0.25)
                let unchanged = try Data(contentsOf: take.screen)
                precondition(original == unchanged)
                try await expect(files.system, media: .audio, seconds: 2)
                names.insert("system.m4a")
            }
            let savedNames = try FileManager.default.contentsOfDirectory(atPath: take.directory!.path)
            precondition(names == Set(savedNames))
            print(mode, quality.rawValue, "OK", names.sorted())
        }
    }
}
