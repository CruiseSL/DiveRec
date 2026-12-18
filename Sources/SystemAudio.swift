import AVFoundation
import ScreenCaptureKit

enum AudioError: Error {
    case displayMissing, cannotWrite, noAudio, incomplete, mixFailed
}

// ScreenCaptureKit only supplies playback audio. The main video still goes through x264.
final class SystemAudio: NSObject, SCStreamOutput, SCStreamDelegate {
    private let queue = DispatchQueue(label: "DiveRec.systemAudio")
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private var stream: SCStream?
    private var first: Double?
    private var failed = false
    private var closing = false
    let url: URL

    init(url: URL) throws {
        self.url = url
        writer = try AVAssetWriter(outputURL: url, fileType: .m4a)
        input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 2,
            AVSampleRateKey: 48_000, AVEncoderBitRateKey: 192_000
        ])
        input.expectsMediaDataInRealTime = true
        super.init()
        guard writer.canAdd(input) else { throw AudioError.cannotWrite }
        writer.add(input)
    }

    func start(on id: CGDirectDisplayID) async throws {
        let available = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        guard let display = available.displays.first(where: { $0.displayID == id }) else {
            throw AudioError.displayMissing
        }
        let configuration = SCStreamConfiguration()
        configuration.width = 4
        configuration.height = 4
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        configuration.capturesAudio = true
        configuration.sampleRate = 48_000
        configuration.channelCount = 2
        configuration.excludesCurrentProcessAudio = true
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let source = SCStream(filter: filter, configuration: configuration, delegate: self)
        try source.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        guard writer.startWriting() else { throw AudioError.cannotWrite }
        do {
            try await source.startCapture()
            stream = source
        } catch {
            try? source.removeStreamOutput(self, type: .audio)
            writer.cancelWriting()
            throw error
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        queue.async { if !self.closing { self.failed = true } }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, !closing, buffer.isValid, buffer.dataReadiness == .ready,
              buffer.numSamples > 0, buffer.presentationTimeStamp.isNumeric else { return }
        if first == nil {
            first = buffer.presentationTimeStamp.seconds
            writer.startSession(atSourceTime: buffer.presentationTimeStamp)
        }
        if !input.isReadyForMoreMediaData || !input.append(buffer) { failed = true }
    }

    func endInput() {
        queue.sync { closing = true }
    }

    func finish() async throws -> Double {
        endInput()
        if let stream {
            try? await stream.stopCapture()
            try? stream.removeStreamOutput(self, type: .audio)
            self.stream = nil
        }
        guard let start = queue.sync(execute: { first }) else {
            writer.cancelWriting()
            throw AudioError.noAudio
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed, !queue.sync(execute: { failed }) else {
            throw AudioError.incomplete
        }
        return start
    }
}

struct AudioFiles {
    let movie: URL
    let separate: Bool

    init(movie: URL, separate: Bool = false) {
        self.movie = movie
        self.separate = separate
    }
    func sibling(_ suffix: String) -> URL {
        let name = separate ? String(suffix.dropFirst()) : movie.deletingPathExtension().lastPathComponent + suffix
        return movie.deletingLastPathComponent().appendingPathComponent(name)
    }
    var raw: URL { sibling("-playback.m4a") }
    var microphone: URL { sibling("-mic.m4a") }
    var system: URL { sibling("-system.m4a") }
    var mixed: URL { sibling("-mix.mp4") }

    static func offset(systemStart: Double, movieStart: Double?, launch: Double) -> Double {
        // Some sources report timestamps relative to zero. Reject incompatible epochs.
        let anchor = movieStart.flatMap { abs($0 - launch) < 10 ? $0 : nil } ?? launch
        return abs(systemStart - anchor) < 10 ? systemStart - anchor : 0
    }

    func commands(offset: Double, duration: Double) -> [[String]] {
        // Trim early playback or insert leading silence before mixing.
        let frames = Int((abs(offset) * 48000).rounded())
        let align = offset < 0 ? "atrim=start_sample=\(frames),asetpts=PTS-STARTPTS"
                               : "adelay=\(frames)S:all=1"
        let length = Int((duration * 48000).rounded())
        let filter = "[0:a]aformat=channel_layouts=stereo[voice];" +
            "[voice][1:a]amix=inputs=2:duration=longest:weights='1 0.75':normalize=0," +
            "alimiter=limit=0.95:level=0:latency=1[mix]"
        let common = ["-nostdin", "-loglevel", "error", "-n"]
        let trim = "aresample=48000,\(align),apad=whole_len=\(length),atrim=end_sample=\(length)"
        let stem = common + ["-i", raw.path, "-af", trim, "-c:a", "aac", "-b:a", "192k", system.path]
        let video = common + ["-i", movie.path, "-i", system.path,
                "-filter_complex", filter, "-map", "0:v:0", "-map", "[mix]",
                "-c:v", "copy", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", mixed.path,
                "-map", "0:a:0", "-c:a", "copy", microphone.path]
        return separate ? [stem] : [stem, video]
    }

    private func run(_ args: [String], encoder: String, timeout: TimeInterval) async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: encoder)
        process.arguments = args
        process.standardInput = FileHandle.nullDevice
        try await withCheckedThrowingContinuation { (result: CheckedContinuation<Void, Error>) in
            process.terminationHandler = { p in
                if p.terminationStatus == 0 { result.resume() }
                else { result.resume(throwing: AudioError.mixFailed) }
            }
            do {
                try process.run()
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [weak process] in
                    guard let process, process.isRunning else { return }
                    process.terminate()
                    DispatchQueue.global().asyncAfter(deadline: .now() + 3) {
                        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
                    }
                }
            } catch { result.resume(throwing: error) }
        }
    }

    // Only swap in the mixed MP4 after all three outputs have been written successfully.
    func mix(encoder: String, offset: Double) async throws {
        let duration = try await AVURLAsset(url: movie).load(.duration).seconds
        guard duration.isFinite, duration > 0, offset.isFinite, abs(offset) < duration else {
            throw AudioError.mixFailed
        }
        for command in commands(offset: offset, duration: duration) {
            try await run(command, encoder: encoder, timeout: max(20, duration))
        }
        for file in (separate ? [system] : [mixed, microphone, system]) {
            let time = try await AVURLAsset(url: file).load(.duration).seconds
            guard time.isFinite, time > 0, abs(time-duration) < 1 else { throw AudioError.mixFailed }
        }
        if !separate { _ = try FileManager.default.replaceItemAt(movie, withItemAt: mixed) }
        try? FileManager.default.removeItem(at: raw)
    }
}
