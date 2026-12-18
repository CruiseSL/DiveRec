import AppKit
import AVFoundation
import CoreGraphics

enum Language: String, CaseIterable {
    case system, en, zh
    static var selected: Language {
        get { Language(rawValue: UserDefaults.standard.string(forKey: "language") ?? "") ?? .system }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "language") }
    }
    var chinese: Bool {
        self == .zh || (self == .system && (Locale.preferredLanguages.first ?? "").hasPrefix("zh"))
    }
}

func tr(_ english: String, _ chinese: String) -> String {
    Language.selected.chinese ? chinese : english
}

struct InputDevice: Equatable {
    let id: String
    let name: String
    var screenID: CGDirectDisplayID? = nil
}

struct InputSelection: Equatable {
    let display: String
    let microphone: String

    // Keep a missing selection distinct from having no preference at first launch.
    func resolve(in devices: InputList) -> CaptureSource? {
        guard let index = devices.displays.firstIndex(where: { $0.id == display }),
              devices.microphones.contains(where: { $0.id == microphone }),
              !microphone.isEmpty else { return nil }
        return CaptureSource(displayIndex: index, microphoneID: microphone)
    }
}

struct CaptureSource: Equatable {
    let displayIndex: Int
    let microphoneID: String

    var arguments: [String] {
        ["-f", "avfoundation", "-framerate", Capture.frameRate, "-capture_cursor", "1",
         "-pixel_format", "nv12", "-audio_device_id", "uid:" + microphoneID,
         "-i", "Capture screen \(displayIndex):none"]
    }
}

struct InputList {
    var displays: [InputDevice] = []
    var microphones: [InputDevice] = []
    var preferredMic: String?

    @MainActor static func cameras() -> [InputDevice] {
        let discovery = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external],
                                                        mediaType: .video, position: .unspecified)
        return discovery.devices.filter { $0.isConnected }.map {
            let name = $0.deviceType == .builtInWideAngleCamera ? tr("Built-in camera", "内置摄像头") : $0.localizedName
            return InputDevice(id: $0.uniqueID, name: name)
        }
    }

    @MainActor static func current() -> InputList {
        var list = InputList()
        // FFmpeg's AVFoundation input enumerates CGGetActiveDisplayList, not NSScreen.screens.
        var count: UInt32 = 0
        if CGGetActiveDisplayList(0, nil, &count) == .success && count > 0 {
            var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
            if CGGetActiveDisplayList(count, &ids, &count) == .success {
                list.displays = ids.prefix(Int(count)).enumerated().map { index, id in
                    let screen = NSScreen.screens.first { s in
                        (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
                    }
                    let name = CGDisplayIsBuiltin(id) != 0 ? tr("Built-in display", "内建显示器")
                        : (screen?.localizedName ?? tr("Display", "显示器"))
                    let mode = CGDisplayCopyDisplayMode(id)
                    let dimensions = mode.map { "  ·  \($0.pixelWidth) × \($0.pixelHeight)" } ?? ""
                    let stableID = CGDisplayCreateUUIDFromDisplayID(id)
                        .map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String } ?? "display-\(id)"
                    return InputDevice(id: stableID, name: "\(index + 1)  ·  \(name)\(dimensions)", screenID: id)
                }
            }
        }
        let mics = AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone], mediaType: .audio, position: .unspecified).devices
        list.microphones = mics.map { mic in
            let name = mic.uniqueID == "BuiltInMicrophoneDevice"
                ? tr("Built-in microphone", "内置麦克风") : mic.localizedName
            return InputDevice(id: mic.uniqueID, name: name)
        }
        list.preferredMic = mics.first(where: { $0.uniqueID == "BuiltInMicrophoneDevice" })?.uniqueID
            ?? AVCaptureDevice.default(for: .audio)?.uniqueID
        return list
    }
}
