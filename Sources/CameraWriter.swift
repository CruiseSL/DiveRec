import Foundation
import Darwin

enum CameraQuality: String, CaseIterable {
    case light = "720p"
    case hd = "1080p"

    var width: Int { self == .hd ? 1920 : 1280 }
    var height: Int { self == .hd ? 1080 : 720 }
    var title: String {
        self == .hd ? tr("1080p · HD · 30 fps", "1080p · 高清 · 30 帧")
                    : tr("720p · Light · 30 fps", "720p · 轻量 · 30 帧")
    }

    func arguments(output: URL) -> [String] {
        ["-hide_banner", "-nostdin", "-loglevel", "error", "-n",
         "-f", "rawvideo", "-pixel_format", "nv12", "-video_size", "\(width)x\(height)",
         "-framerate", Capture.frameRate, "-i", "pipe:0", "-map", "0:v:0", "-an",
         "-c:v", "libx264", "-threads", "3", "-preset", "veryfast", "-tune", "zerolatency",
         "-pix_fmt", "yuv420p", "-b:v", self == .hd ? "6M" : "3M", "-g", "60",
         "-video_track_timescale", "60000", "-movflags", "+hybrid_fragmented+frag_keyframe", output.path]
    }
}

struct HeatAdvice {
    let label: String
    let hint: String
    let urgent: Bool

    init(_ state: ProcessInfo.ThermalState, hdCamera: Bool) {
        let light = tr("Try 720p for the next take.", "建议下一次录制选 720p。")
        let reduce = tr("Reduce background load.", "建议减少后台任务。")
        urgent = state == .serious || state == .critical
        switch state {
        case .nominal:
            label = tr("Thermal pressure normal", "热状态正常")
            hint = ""
        case .fair:
            label = tr("Warming up", "温度升高")
            hint = hdCamera ? light : reduce
        case .serious:
            label = tr("High thermal pressure", "温度偏高")
            hint = hdCamera ? light : tr("Save soon and let your Mac cool.", "建议尽快保存并让电脑降温。")
        case .critical:
            label = tr("Critical heat", "温度过高")
            hint = tr("Stop and save now to let your Mac cool.", "建议立即停止并保存，让电脑降温。")
        @unknown default:
            label = tr("Thermal status unavailable", "无法读取热状态")
            hint = ""
        }
    }
}

// The screen and the microphone share one input. Camera times have already been converted
// to host seconds. Recompute the frame index for EVERY sample so dropped frames never
// advance the rest of the face track relative to speech.
struct CameraTimeline {
    let origin: Double
    private(set) var written = 0
    private(set) var repeats = 0
    private(set) var skipped = 0
    static let fps = 30
    static let stallLimit = 2 * fps

    mutating func frames(through time: Double, limit: Int? = nil) throws -> Int {
        let position = (time - origin) * Double(Self.fps)
        guard position.isFinite, abs(position) < Double(Int.max / 2) else { throw CameraFailure.timing }
        let end = min(Int(position.rounded()) + 1, limit ?? Int.max)
        if end <= written {
            skipped += 1
            return 0
        }
        let count = end - written
        guard count <= Self.stallLimit else { throw CameraFailure.timing }
        written = end
        repeats += count - 1
        return count
    }
}

enum CameraFailure: Error {
    case device, format, firstFrame, timing, encoder
}

// All writer calls are serialized on the camera sample queue. Encoding never blocks
// AVFoundation's screen/mic helper, the UI, or ScreenCaptureKit's playback queue.
final class CameraWriter {
    private let process = Process()
    private let pipe = Pipe()
    private let terminated = DispatchSemaphore(value: 0)
    private let frameBytes: Int
    private let limit: Int?
    private var pending = [(Double, Data)]()
    private var previous: Data?
    private(set) var timeline: CameraTimeline?
    private(set) var failed = false
    private var finished = false
    private var anchorSet = false

    init(encoder: String, output: URL, quality: CameraQuality, seconds: Int?) throws {
        frameBytes = quality.width * quality.height * 3 / 2
        limit = seconds.map { $0 * CameraTimeline.fps }
        let fd = pipe.fileHandleForWriting.fileDescriptor
        guard fcntl(fd, F_SETNOSIGPIPE, 1) == 0,
              fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK) == 0 else { throw CameraFailure.encoder }
        process.executableURL = URL(fileURLWithPath: encoder)
        process.arguments = quality.arguments(output: output)
        process.standardInput = pipe
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [terminated] _ in terminated.signal() }
        try process.run()
    }

    func setOrigin(_ hostTime: Double) throws {
        guard !anchorSet, !failed, !finished else { return }
        anchorSet = true
        timeline = CameraTimeline(origin: hostTime)
        try drain(keeping: 5)
    }

    func append(_ bytes: Data, at time: Double) throws {
        guard !failed, !finished else { return }
        guard bytes.count == frameBytes else { throw CameraFailure.format }
        // Screen and microphone may finish at slightly different times for a timed
        // take. Ignore post-deadline samples so they cannot flush the reserved tail
        // before we know the actual number of frames written to screen.mp4.
        if let limit, let timeline,
           time >= timeline.origin + Double(limit) / Double(CameraTimeline.fps) { return }
        pending.append((time, bytes))
        if anchorSet {
            // Reserve a short tail to discard frames received while the screen file closes.
            try drain(keeping: 5)
        } else if pending.count > 24 {
            pending.removeFirst()
        }
    }

    private func drain(keeping tail: Int, end: Int? = nil) throws {
        while pending.count > tail {
            let (time, bytes) = pending.removeFirst()
            guard let count = try timeline?.frames(through: time, limit: end ?? limit), count > 0 else { continue }
            for _ in 1..<count { try send(previous ?? bytes) }
            try send(bytes)
            previous = bytes
        }
    }

    private func send(_ bytes: Data) throws {
        let fd = pipe.fileHandleForWriting.fileDescriptor
        let deadline = DispatchTime.now() + .seconds(2)
        try bytes.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { throw CameraFailure.encoder }
            var sent = 0
            while sent < raw.count {
                let count = Darwin.write(fd, base.advanced(by: sent), raw.count - sent)
                if count > 0 { sent += count; continue }
                if count < 0 && errno == EINTR { continue }
                guard count < 0 && errno == EAGAIN, DispatchTime.now() < deadline else { throw CameraFailure.encoder }
                var entry = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
                let result = poll(&entry, 1, 100)
                if result < 0 && errno != EINTR { throw CameraFailure.encoder }
            }
        }
    }

    // On disconnect close the encoder immediately, keeping the real camera segment.
    // On a normal stop pad only a small capture tail, never an arbitrary freeze.
    @discardableResult
    func finish(screenFrames: Int?, interrupted: Bool = false) -> Bool {
        if finished { return !failed }
        finished = true
        do {
            let end = screenFrames.map { min($0, limit ?? $0) }
            try drain(keeping: 0, end: end)
            if let end, let actual = timeline?.written, let previous, !interrupted {
                guard end > 0, end >= actual, end - actual <= CameraTimeline.stallLimit else {
                    throw CameraFailure.timing
                }
                for _ in actual..<end { try send(previous) }
            }
        } catch { failed = true }
        pending.removeAll()
        previous = nil
        try? pipe.fileHandleForWriting.close()
        if terminated.wait(timeout: .now() + 8) == .timedOut {
            if process.isRunning { process.terminate() }
            if terminated.wait(timeout: .now() + 2) == .timedOut, process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
            failed = true
        } else if process.terminationStatus != 0 { failed = true }
        if interrupted || (timeline?.written ?? 0) == 0 { failed = true }
        return !failed
    }
}
