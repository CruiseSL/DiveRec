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

    static func image(_ quality: CameraQuality) throws -> Data {
        var image: CVPixelBuffer?
        let attributes = [kCVPixelBufferBytesPerRowAlignmentKey: 512] as CFDictionary
        let code = CVPixelBufferCreate(kCFAllocatorDefault, quality.width, quality.height,
                                       kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, attributes, &image)
        guard code == kCVReturnSuccess, let image else { throw CameraFailure.format }
        CVPixelBufferLockBaseAddress(image, [])
        for plane in 0...1 {
            let base = CVPixelBufferGetBaseAddressOfPlane(image, plane)!
            let stride = CVPixelBufferGetBytesPerRowOfPlane(image, plane)
            for y in 0..<CVPixelBufferGetHeightOfPlane(image, plane) {
                memset(base.advanced(by: y * stride), plane == 0 ? Int32(32 + y % 125) : 128, quality.width)
            }
        }
        CVPixelBufferUnlockBaseAddress(image, [])
        let bytes = try CameraCapture.packed(image, quality: quality)
        precondition(bytes.count == quality.width * quality.height * 3 / 2)
        precondition(bytes[quality.width] == 33 && bytes.last == 128)
        return bytes
    }

    static func main() async throws {
        let temp = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let encoder = CommandLine.arguments[2]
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
