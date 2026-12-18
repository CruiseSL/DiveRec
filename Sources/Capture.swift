import Foundation

enum Capture {
    static var encoder: String? {
        let path = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/ffmpeg").path
        return FileManager.default.isExecutableFile(atPath: path) ? path : nil
    }
    static let frameRate = "30"

    static func destination(in directory: URL, date: Date = Date()) -> URL {
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyyMMdd-HHmmss"
        return directory.appendingPathComponent("DiveRec-\(stamp.string(from: date))-\(UUID().uuidString.prefix(6)).mp4")
    }

    static func arguments(for url: URL, seconds: Int? = nil, source: [String],
                          microphone: URL? = nil) -> [String] {
        let resample = microphone == nil ? "aresample=48000" : "aresample=48000:async=100:first_pts=0"
        let meter = resample + ",asetnsamples=n=12000:p=0," +
            "astats=metadata=1:reset=1:measure_perchannel=none:measure_overall=Peak_level," +
            "ametadata=mode=print:key=lavfi.astats.Overall.Peak_level"
        let duration = seconds.map { ["-t", String($0)] } ?? []
        let head = ["-hide_banner", "-nostats", "-loglevel", "info", "-n"] + source
        // AVFoundation may report a microsecond time base without a nominal frame rate.
        let video = ["-map", "0:v:0", "-r:v", frameRate, "-fps_mode:v", "cfr",
                     "-vf", "pad=ceil(iw/2)*2:ceil(ih/2)*2", "-pix_fmt", "yuv420p",
                     "-c:v", "libx264", "-preset", "veryfast", "-tune", "zerolatency",
                     "-b:v", "14M", "-g", "60", "-video_track_timescale", "60000"]
        let audio = ["-map", "0:a:0", "-af", meter, "-c:a", "aac", "-b:a", "160k", "-ar", "48000"]
        let flags = ["-movflags", "+hybrid_fragmented+frag_keyframe", "-progress", "pipe:2"]
        if let microphone {
            // A time limit is per output. The microphone is opened only once.
            let screen = head + duration + video + ["-an"] + flags + [url.path]
            return screen + duration + audio + ["-vn", microphone.path]
        }
        return head + duration + video + audio + flags + [url.path]
    }
}

struct TakeFiles {
    let directory: URL?
    let screen: URL
    let camera: URL?
    let microphone: URL?

    init(destination: URL, separate: Bool) {
        let folder = destination.deletingLastPathComponent().appendingPathComponent(
            destination.deletingPathExtension().lastPathComponent, isDirectory: true)
        directory = separate ? folder : nil
        screen = separate ? folder.appendingPathComponent("screen.mp4") : destination
        camera = directory?.appendingPathComponent("camera.mp4")
        microphone = directory?.appendingPathComponent("mic.m4a")
    }

    // Do not reuse a directory if a name collision occurs, even after an interrupted take.
    func create() throws {
        if let directory {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        }
    }
}

// FFmpeg progress and the signal meter both refer to streams going into this take.
struct CaptureStatus {
    var inputStart: Double?
    var frames = 0
    var maxPeak = -Double.infinity
    var lastPeak = -Double.infinity
    var lowSamples = 0
    var samples = 0
    var lastError = ""
    private var pending = Data()

    mutating func accept(_ chunk: Data) {
        pending.append(chunk)
        while let newline = pending.firstIndex(of: 10) {
            let line = String(decoding: pending[..<newline], as: UTF8.self)
            pending.removeSubrange(...newline)
            if line.contains("Duration:"), let range = line.range(of: "start: ") {
                inputStart = Double(line[range.upperBound...].prefix(while: { $0 != "," }))
            } else if let key = line.range(of: "lavfi.astats.Overall.Peak_level="),
               let v = Double(line[key.upperBound...]), !v.isNaN {
                lastPeak = v
                maxPeak = max(maxPeak, v)
                samples += 1
                lowSamples = v < -55 ? lowSamples + 1 : 0
            } else if line.hasPrefix("frame="),
                      let value = Int(line.dropFirst(6).trimmingCharacters(in: .whitespaces)) {
                frames = max(frames, value)
            } else if line.contains("No space left") {
                lastError = tr("Out of disk space. Free up space and retry.", "磁盘空间不足。请先腾出空间。")
            } else if line.contains("Unknown encoder") && line.contains("libx264") {
                lastError = tr("The bundled FFmpeg lacks libx264. Reinstall DiveRec.", "内置 FFmpeg 缺少 libx264，请重新安装 DiveRec。")
            } else if line.contains("Permission denied") || line.contains("not authorized") {
                lastError = tr("Check screen recording and microphone access, then reopen DiveRec.", "请检查屏幕录制和麦克风权限，重新打开应用。")
            } else if line.contains("matches no streams") || line.localizedCaseInsensitiveContains("device not found") || line.contains("Invalid device index") {
                lastError = tr("A selected device is unavailable. Check both inputs.", "找不到所选设备，请检查显示器和麦克风。")
            }
        }
    }

    var ready: Bool { frames > 0 && samples > 0 }
    var warning: String? {
        if !ready { return tr("Missing audio or video data.", "没有同时收到画面和麦克风数据。") }
        if maxPeak < -75 { return tr("The microphone was nearly silent. Check the input before recording again.", "麦克风全程几乎无声，请检查输入设备再录。") }
        if maxPeak < -45 { return tr("The microphone level was very low. Check playback.", "麦克风声音很轻，建议先回放确认。") }
        return nil
    }
}

// Consume stderr off the main thread until EOF so progress and errors are drained before completion.
final class EncoderSession {
    private let process = Process()
    private let input = Pipe()
    private let diagnostics = Pipe()

    func start(executable: String, arguments: [String], update: @escaping (CaptureStatus) -> Void,
               exited: @escaping (Int32, CaptureStatus) -> Void) throws {
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        process.standardError = diagnostics
        try process.run()
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            var stats = CaptureStatus()
            while true {
                let data = diagnostics.fileHandleForReading.availableData
                if data.isEmpty { break }
                stats.accept(data)
                let snapshot = stats
                DispatchQueue.main.async { update(snapshot) }
            }
            process.waitUntilExit()
            let final = stats
            let code = process.terminationStatus
            DispatchQueue.main.async { exited(code, final) }
        }
    }

    func stop() {
        guard process.isRunning else { return }
        try? input.fileHandleForWriting.write(contentsOf: Data("q\n".utf8))
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [self] in
            if process.isRunning { process.interrupt() }
        }
    }
}
