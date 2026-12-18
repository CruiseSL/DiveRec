import Foundation

@main
struct Checks {
    static func main() throws {
        var meter = CaptureStatus()
        func feed(_ value: String) { meter.accept(Data(value.utf8)) }
        feed("  Duration: N/A, start: 400.750000, bitrate: N/A\n")
        precondition(meter.inputStart == 400.75)
        feed("frame= 18\n[Parsed_ametadata] lavfi.astats.Over")
        precondition(!meter.ready)
        feed("all.Peak_level=-inf\n")
        precondition(meter.ready && meter.warning != nil)
        feed("[Parsed_ametadata] lavfi.astats.Overall.Peak_level=-50.0\n")
        precondition(meter.warning != nil)
        feed("[Parsed_ametadata] lavfi.astats.Overall.Peak_level=-21.3\n")
        precondition(meter.samples == 3 && meter.maxPeak == -21.3 && meter.warning == nil && meter.lowSamples == 0)
        feed("No space left on device\n")
        precondition(!meter.lastError.isEmpty)
        feed("Unknown encoder 'libx264'\n")
        precondition(meter.lastError.contains("libx264"))
        let temp = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let url = Capture.destination(in: temp)
        precondition(url.lastPathComponent.hasPrefix("DiveRec-") && url.pathExtension == "mp4")
        precondition(url != Capture.destination(in: temp))
        let mic = InputDevice(id: "usb:42", name: "External")
        let speakers = InputDevice(id: "BuiltInMicrophoneDevice", name: "Built-in")
        let laptop = InputDevice(id: "A", name: "Display")
        let external = InputDevice(id: "B", name: "Display")
        var devices = InputList(displays: [laptop, external], microphones: [speakers, mic])
        let selected = InputSelection(display: "B", microphone: "usb:42")
        let requested = selected.resolve(in: devices)!
        let args = Capture.arguments(for: url, source: requested.arguments)
        precondition(args.contains("uid:usb:42") && args.contains("Capture screen 1:none"))
        devices.displays.reverse()
        devices.microphones.reverse()
        precondition(selected.resolve(in: devices)?.displayIndex == 0)
        precondition(selected.resolve(in: devices)?.microphoneID == "usb:42")
        devices.microphones.removeFirst()
        precondition(selected.resolve(in: devices) == nil, "Never silently switch microphones")
        devices.displays.removeFirst()
        devices.microphones.append(mic)
        precondition(selected.resolve(in: devices) == nil, "Never silently switch displays")
        let original = InputSelection(display: "A", microphone: speakers.id)
        let originalArgs = original.resolve(in: devices)!.arguments
        precondition(originalArgs.contains("uid:BuiltInMicrophoneDevice") && originalArgs.contains("Capture screen 0:none"))
        precondition(!Language.en.chinese && Language.zh.chinese)
        precondition(args.contains("-n") && !args.contains("-y") && args.contains("0:a:0"))
        func option(_ key: String) -> String? {
            guard let i = args.firstIndex(of: key), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        precondition(option("-c:v") == "libx264" && !args.contains("h264_videotoolbox"))
        precondition(option("-r:v") == option("-framerate") && option("-fps_mode:v") == "cfr")
        precondition(option("-framerate") == "30" && option("-b:v") == "14M" && option("-g") == "60")
        precondition(option("-c:a") == "aac" && option("-ar") == "48000" && !args.contains("-realtime"))
        print("Meter, partial reads, errors, unique filenames, explicit inputs and CPU encoding OK")
        let path = CommandLine.arguments[2]
        let mode = CommandLine.arguments.last!
        let source = [
            "-re", "-f", "lavfi", "-i",
            "testsrc2=duration=5:size=640x360:rate=30,format=nv12[out0];" +
            (mode == "silence" ? "anullsrc=r=48000:cl=mono:d=5,aformat=sample_fmts=flt" : "sine=frequency=510:duration=5:sample_rate=48000") + "[out1]"
        ]
        let encoder = EncoderSession()
        var didStop = false
        try encoder.start(executable: path, arguments: Capture.arguments(for: url, seconds: 4, source: source),
            update: { stats in
                if mode == "stop" && !didStop && stats.frames >= 36 {
                    didStop = true
                    encoder.stop()
                }
            }, exited: { code, stats in
                print("code", code, "frames", stats.frames, "peak", stats.maxPeak, "blocks", stats.samples, stats.lastError)
                print("file", url.path)
                let stopOK = mode != "stop" || (didStop && stats.frames < 115)
                let signalOK = mode == "silence" ? stats.warning != nil : stats.warning == nil
                exit(code == 0 && stats.ready && stopOK && signalOK ? 0 : 1)
            })
        DispatchQueue.main.asyncAfter(deadline: .now() + 11) { encoder.stop(); exit(2) }
        RunLoop.main.run()
    }
}
