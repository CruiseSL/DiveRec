import AppKit
import AVFoundation
import CoreGraphics

@main
@MainActor
final class Recorder: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 540, height: 600),
                                  styleMask: [.titled, .closable, .miniaturizable],
                                  backing: .buffered, defer: false)
    private let heading = NSTextField(labelWithString: "")
    private let detail = NSTextField(wrappingLabelWithString: "")
    private let format = NSTextField(labelWithString: "")
    private let displayLabel = NSTextField(labelWithString: "")
    private let micLabel = NSTextField(labelWithString: "")
    private let language = NSPopUpButton()
    private let display = NSPopUpButton()
    private let microphone = NSPopUpButton()
    private let playback = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let cameraMode = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let mirrorCamera = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let cameraMenu = NSPopUpButton()
    private let qualityMenu = NSPopUpButton()
    private let cameraLabel = NSTextField(labelWithString: "")
    private let qualityLabel = NSTextField(labelWithString: "")
    private let preview = NSButton()
    private let heat = NSTextField(labelWithString: "")
    private var selectedCamera = UserDefaults.standard.string(forKey: "cameraID")
    private var quality = CameraQuality(rawValue: UserDefaults.standard.string(forKey: "cameraQuality") ?? "") ?? .hd
    private var camera: CameraCapture?
    private var previewPanel: NSPanel?
    private weak var previewLayer: AVCaptureVideoPreviewLayer?
    private var cameraLost = false
    private var originSent = false
    private var approximateStart = false
    private var heatAdvice: HeatAdvice {
        HeatAdvice(ProcessInfo.processInfo.thermalState, hdCamera: cameraMode.state == .on && quality == .hd)
    }
    private var systemAudio: SystemAudio?
    private var preparing = false
    private var activity: NSObjectProtocol?
    private var anchor = 0.0
    private let primary = NSButton()
    private let test = NSButton()
    private let folder = NSButton()
    private let reload = NSButton()
    private var selectedDisplay = UserDefaults.standard.string(forKey: "displayID")
    private var selectedMic = UserDefaults.standard.string(forKey: "micID")
    private var selection: InputSelection? {
        guard let display = selectedDisplay, let mic = selectedMic else { return nil }
        return InputSelection(display: display, microphone: mic)
    }
    private var indicator: NSStatusItem?
    private var directory: URL {
        FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DiveRec", isDirectory: true)
    }
    private var file: URL?
    private var session: EncoderSession?
    private var timer: Timer?
    private var tick = Date()
    private var stats = CaptureStatus()
    private var isTest = false
    private var ending = false
    private var pendingQuit = false
    private var setupURL: URL?
    private var waiting = false
    private var interrupted = false
    private var countdown = 0
    private var lastFrames = 0
    private var lastSamples = 0
    private var lastVideo = Date()
    private var lastAudio = Date()

    static func main() {
        let app = NSApplication.shared
        let controller = Recorder()
        app.setActivationPolicy(.regular)
        app.delegate = controller
        withExtendedLifetime(controller) { app.run() }
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        window.title = "DiveRec"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        let content = window.contentView!
        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.frame = NSRect(x: 19, y: 514, width: 68, height: 68)
        let name = NSTextField(labelWithString: "DiveRec")
        name.font = .systemFont(ofSize: 24, weight: .bold)
        name.frame = NSRect(x: 94, y: 546, width: 230, height: 31)
        format.frame = NSRect(x: 94, y: 521, width: 262, height: 21)
        format.font = .systemFont(ofSize: 13, weight: .medium)
        format.textColor = .secondaryLabelColor
        language.frame = NSRect(x: 357, y: 535, width: 157, height: 30)
        language.action = #selector(languageChanged)
        language.target = self
        for element in [icon, name, format, language] { content.addSubview(element) }
        for y in [501, 82] {
            let separator = NSBox()
            separator.boxType = .separator
            separator.frame = NSRect(x: 26, y: y, width: 488, height: 1)
            content.addSubview(separator)
        }
        for (label, popup, symbol, y) in [(displayLabel, display, "display", 454),
                                          (micLabel, microphone, "mic", 408),
                                          (cameraLabel, cameraMenu, "video", 282),
                                          (qualityLabel, qualityMenu, "slider.horizontal.3", 239)] {
            let image = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil)!)
            image.frame = NSRect(x: 25, y: y + 5, width: 24, height: 21)
            image.contentTintColor = .secondaryLabelColor
            label.font = .systemFont(ofSize: 14, weight: .medium)
            label.frame = NSRect(x: 54, y: y + 4, width: 97, height: 22)
            let compact = popup === cameraMenu || popup === qualityMenu
            popup.frame = NSRect(x: 149, y: y - 1, width: compact ? 236 : 365, height: 32)
            popup.action = #selector(inputChanged(_:))
            popup.target = self
            popup.setAccessibilityTitleUIElement(label)
            for element in [image, label, popup] { content.addSubview(element) }
        }
        playback.frame = NSRect(x: 151, y: 363, width: 368, height: 32)
        playback.state = .off
        playback.target = self
        playback.action = #selector(reloadDevices)
        content.addSubview(playback)
        cameraMode.frame = NSRect(x: 151, y: 324, width: 368, height: 32)
        cameraMode.state = .off
        cameraMode.target = self
        cameraMode.action = #selector(reloadDevices)
        mirrorCamera.frame = NSRect(x: 398, y: 282, width: 120, height: 32)
        mirrorCamera.state = UserDefaults.standard.bool(forKey: "mirrorCamera") ? .on : .off
        mirrorCamera.target = self
        mirrorCamera.action = #selector(mirrorChanged(_:))
        preview.frame = NSRect(x: 392, y: 237, width: 122, height: 34)
        preview.bezelStyle = .rounded
        preview.target = self
        preview.action = #selector(showPreview)
        heat.frame = NSRect(x: 26, y: 196, width: 490, height: 24)
        heat.font = .systemFont(ofSize: 13, weight: .medium)
        for element in [cameraMode, mirrorCamera, preview, heat] { content.addSubview(element) }
        NotificationCenter.default.addObserver(self, selector: #selector(thermalChanged),
                                                name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
        reload.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: nil)
        reload.bezelStyle = .accessoryBarAction
        reload.frame = NSRect(x: 480, y: 157, width: 34, height: 30)
        reload.target = self
        reload.action = #selector(reloadDevices)
        heading.frame = NSRect(x: 25, y: 157, width: 445, height: 26)
        heading.font = .systemFont(ofSize: 17, weight: .semibold)
        detail.frame = NSRect(x: 25, y: 90, width: 490, height: 60)
        detail.font = .systemFont(ofSize: 14)
        for element in [heading, detail, reload] { content.addSubview(element) }
        for (button, x, width, action) in [(folder, 22, 143, #selector(reveal)),
                                           (test, 174, 145, #selector(shortTake)),
                                           (primary, 330, 188, #selector(mainAction))] {
            button.frame = NSRect(x: x, y: 18, width: width, height: 44)
            button.bezelStyle = .rounded
            button.controlSize = .large
            button.target = self
            button.action = action
            content.addSubview(button)
        }
        primary.keyEquivalent = "\r"
        localize()
        for name in [NSApplication.didChangeScreenParametersNotification,
                     AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(devicesChanged), name: name, object: nil)
        }
    }

    private func localize() {
        let menu = NSMenu()
        let app = menu.addItem(withTitle: "DiveRec", action: nil, keyEquivalent: "")
        app.submenu = NSMenu()
        app.submenu?.addItem(withTitle: tr("Quit DiveRec", "退出 DiveRec"),
                             action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        NSApp.mainMenu = menu
        language.removeAllItems()
        language.addItems(withTitles: [tr("System language", "跟随系统"), "English", "简体中文"])
        language.selectItem(at: Language.allCases.firstIndex(of: Language.selected) ?? 0)
        language.setAccessibilityLabel(tr("Language", "界面语言"))
        displayLabel.stringValue = tr("Display", "显示器")
        micLabel.stringValue = tr("Microphone", "麦克风")
        reload.toolTip = tr("Refresh devices", "刷新设备")
        reload.setAccessibilityLabel(reload.toolTip)
        format.stringValue = tr("CPU · H.264 · 30 fps · MP4", "CPU 编码 · H.264 · 30 帧/秒 · MP4")
        playback.title = tr("Record system audio + separate audio files", "录制系统声音并保留独立音轨")
        playback.toolTip = tr("Includes playback from all apps. Use headphones to prevent echo.",
                              "会录到各个应用的播放声，建议戴耳机避免回声。")
        cameraMode.title = tr("Record camera as a separate video", "独立录制摄像头画面")
        cameraMode.toolTip = tr("Saves two silent videos and separate audio files. Preview uses only the camera.",
                                "保存两份无声视频和独立音频。预览只开启摄像头。")
        cameraLabel.stringValue = tr("Camera", "摄像头")
        mirrorCamera.title = tr("Mirror video", "左右镜像")
        mirrorCamera.toolTip = tr("Flip the camera preview and recording horizontally. Text in the camera image will be reversed.",
                                  "左右翻转摄像头预览和录制画面。镜头里的文字也会反向，屏幕录制不受影响。")
        qualityLabel.stringValue = tr("Quality", "画质")
        preview.title = tr("Preview", "预览")
        qualityMenu.removeAllItems()
        qualityMenu.addItems(withTitles: CameraQuality.allCases.map(\.title))
        qualityMenu.selectItem(at: CameraQuality.allCases.firstIndex(of: quality) ?? 1)
        test.title = tr("10s test", "试录 10 秒")
        reloadDevices()
    }

    @objc private func languageChanged() {
        guard language.isEnabled, language.indexOfSelectedItem >= 0 else { return }
        Language.selected = Language.allCases[language.indexOfSelectedItem]
        localize()
    }

    private func populate(_ popup: NSPopUpButton, _ devices: [InputDevice], _ wanted: String?) {
        popup.removeAllItems()
        let current = devices.firstIndex { $0.id == wanted }
        if current == nil {
            popup.addItem(withTitle: devices.isEmpty ? tr("No device found", "未找到设备") : tr("Select a device", "请重新选择设备"))
            popup.lastItem?.isEnabled = false
        }
        // NSMenu accepts duplicate localized names. NSPopUpButton.addItem(withTitle:) drops duplicates.
        for input in devices {
            let item = NSMenuItem(title: input.name, action: nil, keyEquivalent: "")
            item.representedObject = input.id
            popup.menu?.addItem(item)
        }
        popup.selectItem(at: current ?? 0)
    }

    private func updateChoices(_ devices: InputList) {
        if selectedDisplay == nil { selectedDisplay = devices.displays.first?.id }
        if selectedMic == nil {
            selectedMic = devices.microphones.first(where: { $0.id == devices.preferredMic })?.id
                ?? devices.microphones.first?.id
        }
        populate(display, devices.displays, selectedDisplay)
        populate(microphone, devices.microphones, selectedMic)
        if cameraMode.state == .on {
            let cameras = InputList.cameras()
            if selectedCamera == nil { selectedCamera = cameras.first?.id }
            populate(cameraMenu, cameras, selectedCamera)
        } else {
            cameraMenu.removeAllItems()
            cameraMenu.addItem(withTitle: tr("Off", "未开启"))
        }
        updateCameraControls()
    }

    @objc private func inputChanged(_ sender: NSPopUpButton) {
        guard !waiting else { return }
        if sender === qualityMenu {
            guard CameraQuality.allCases.indices.contains(sender.indexOfSelectedItem) else { return }
            quality = CameraQuality.allCases[sender.indexOfSelectedItem]
            UserDefaults.standard.set(quality.rawValue, forKey: "cameraQuality")
            reloadDevices()
            return
        }
        guard let id = sender.selectedItem?.representedObject as? String else { return }
        if sender === cameraMenu {
            selectedCamera = id
            UserDefaults.standard.set(id, forKey: "cameraID")
            reloadDevices()
            return
        }
        if sender === display {
            selectedDisplay = id
            UserDefaults.standard.set(id, forKey: "displayID")
        } else {
            selectedMic = id
            UserDefaults.standard.set(id, forKey: "micID")
        }
        reloadDevices()
    }

    @objc private func reloadDevices() {
        guard !waiting else { return }
        let devices = InputList.current()
        updateChoices(devices)
        if selection?.resolve(in: devices) == nil {
            reset(tr("Check your inputs", "请检查录制设备"),
                  tr("Connect and select a display and a microphone. Refresh the device list if necessary.",
                     "请连接并选择显示器和麦克风。可点右侧按钮刷新设备列表。"))
        } else if cameraMode.state == .on {
            if cameraMenu.selectedItem?.representedObject == nil {
                cameraUnavailable()
            } else {
                let system = playback.state == .on
                reset(tr("Separate tracks", "独立素材录制"),
                      system ? tr("Saves screen.mp4, camera.mp4, mic.m4a and system.m4a. Includes all app sounds. Use headphones.",
                                  "保存屏幕、摄像头、麦克风、系统声音四份素材。会录到所有应用的播放声，建议戴耳机。")
                             : tr("Saves screen.mp4, camera.mp4 and mic.m4a in one folder. Both videos are silent.",
                                  "同一文件夹内保存屏幕、摄像头和麦克风三份素材。两份视频均无声，剪辑时请一起导入音频。"))
            }
        } else if playback.state == .on {
            reset(tr("System audio on", "已开启系统声音"),
                  tr("All app sounds are included. Use headphones to avoid echo. Saves a mixed MP4 and separate mic and system M4A files.",
                     "会录到各应用的播放声。建议戴耳机避免回声。保存混音 MP4，另存麦克风和系统声音两个 M4A 文件。"))
        } else {
            reset(tr("Ready to record", "准备录屏"),
                  tr("Recording starts after 3 seconds. Click the menu bar timer to save to Movies/DiveRec. System audio is excluded.",
                     "倒数 3 秒后开始录制，不录系统音频。点菜单栏计时器即可停止，文件保存在「影片」里的「DiveRec」文件夹。"))
        }
    }

    @objc nonisolated private func devicesChanged() {
        Task { @MainActor in
            if let camera = self.camera, !self.ending,
               !InputList.cameras().contains(where: { $0.id == camera.id }) {
                camera.interrupt()
                self.cameraLost = true
                self.updateCameraControls()
                if self.previewPanel != nil { self.closePreview() }
            }
            if !self.waiting {
                if self.setupURL == nil { self.updateChoices(InputList.current()) }
            } else if self.session != nil && self.selection?.resolve(in: InputList.current()) == nil {
                self.interrupted = true
                self.stop()
            }
        }
    }

    private func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if session != nil { window.orderOut(nil) } else { NSApp.terminate(nil) }
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard session != nil || preparing else {
            camera?.stop()
            return .terminateNow
        }
        pendingQuit = true
        stop()
        return .terminateLater
    }

    private func enableChoices(_ enabled: Bool) {
        for control in [display, microphone, language, test, reload, playback, cameraMode] as [NSControl] {
            control.isEnabled = enabled
        }
        updateCameraControls()
    }

    private func reset(_ title: String, _ message: String) {
        timer?.invalidate()
        camera?.stop()
        camera = nil
        if let item = indicator { NSStatusBar.system.removeStatusItem(item) }
        indicator = nil
        session = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity); self.activity = nil }
        countdown = 0
        waiting = false
        ending = false
        preparing = false
        setupURL = nil
        heading.stringValue = title
        detail.stringValue = message
        detail.toolTip = nil
        detail.textColor = .secondaryLabelColor
        folder.title = file == nil ? tr("Recordings", "录屏目录") : tr("Show in Finder", "查看文件")
        primary.title = tr("Start recording", "开始录制")
        primary.isEnabled = true
        enableChoices(true)
        updateHeat()
        if pendingQuit { NSApp.reply(toApplicationShouldTerminate: true) } else { show() }
    }

    @objc private func reveal() {
        if let url = file, FileManager.default.fileExists(atPath: url.path) {
            if url.hasDirectoryPath { NSWorkspace.shared.open(url) }
            else { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        } else {
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                NSWorkspace.shared.open(directory)
            } catch { detail.stringValue = error.localizedDescription }
        }
    }

    @objc private func shortTake() { prepare(short: true) }
    @objc private func mainAction() {
        if let url = setupURL { NSWorkspace.shared.open(url); setupURL = nil; primary.title = tr("Check again", "重新检查"); return }
        if session != nil { stop(); return }
        if countdown > 0 { reset(tr("Cancelled", "已取消"), tr("Recording did not start.", "还没有开始录制。")); return }
        prepare(short: false)
    }

    private func permission(_ label: String, pane: String) {
        reset(tr("Allow \(label)", "请允许\(label)"),
              tr("Allow DiveRec in System Settings → Privacy & Security, then quit and reopen the app.",
                 "在「隐私与安全性」中允许 DiveRec 使用\(label)。\n授权后请退出并重新打开 DiveRec。"))
        setupURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane)")
        primary.title = tr("Open Settings", "打开设置")
    }

    private func prepare(short: Bool) {
        guard !waiting && session == nil && countdown == 0 else { return }
        setupURL = nil
        guard Capture.encoder != nil else {
            missingHelper()
            return
        }
        waiting = true
        enableChoices(false)
        primary.isEnabled = false
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            permission(tr("Screen Recording", "屏幕录制"), pane: "ScreenCapture"); return
        }
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: prepareInputs(short)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { ok in
                DispatchQueue.main.async {
                    if ok { self.prepareInputs(short) }
                    else { self.permission(tr("Microphone", "麦克风"), pane: "Microphone") }
                }
            }
        default: permission(tr("Microphone", "麦克风"), pane: "Microphone")
        }
    }

    private func missingHelper() {
        reset(tr("Encoder missing", "找不到编码器"),
              tr("Reinstall DiveRec from the disk image.", "请从磁盘映像重新安装 DiveRec。"))
    }

    private func beginCountdown(_ short: Bool) {
        let devices = InputList.current()
        updateChoices(devices)
        guard selection?.resolve(in: devices) != nil else { unavailable(); return }
        interrupted = false
        isTest = short
        countdown = 3
        heading.stringValue = tr("Starting in 3 seconds", "3 秒后开始")
        primary.title = tr("Cancel", "取消")
        primary.isEnabled = true
        detail.stringValue = short ? tr("Say a few words when the menu bar timer starts. The test saves automatically after 10 seconds.",
                                       "菜单栏开始计时后，请说几句话。试录 10 秒后自动保存。")
                                   : tr("Wait for the menu bar timer before starting your demo.",
                                        "请在菜单栏开始计时后再开始演示。")
        timer = Timer.scheduledTimer(timeInterval: 1, target: self, selector: #selector(countDown), userInfo: nil, repeats: true)
    }

    private func unavailable() {
        updateChoices(InputList.current())
        reset(tr("Input unavailable", "设备不可用"),
              tr("Select a connected display and microphone, then try again.",
                 "请重新选择已连接的显示器和麦克风，再开始录制。"))
    }

    @objc private func countDown() {
        countdown -= 1
        if countdown > 0 { heading.stringValue = tr("Starting in \(countdown)…", "\(countdown) 秒后开始"); return }
        timer?.invalidate()
        guard let encoder = Capture.encoder else { missingHelper(); return }
        preparing = true
        primary.isEnabled = false
        heading.stringValue = tr("Starting…", "正在启动…")
        Task { await startRecording(encoder) }
    }

    private func startRecording(_ encoder: String) async {
        let devices = InputList.current()
        guard let source = selection?.resolve(in: devices) else { unavailable(); return }
        let take = TakeFiles(destination: Capture.destination(in: directory), separate: cameraMode.state == .on)
        let output = take.screen
        let audio = AudioFiles(movie: output, separate: take.directory != nil)
        if take.camera != nil && camera?.healthy != true { cameraUnavailable(); return }
        let writer = EncoderSession()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try take.create()
            if playback.state == .on {
                guard let id = devices.displays[source.displayIndex].screenID else { unavailable(); return }
                let capture = try SystemAudio(url: audio.raw)
                try await capture.start(on: id)
                systemAudio = capture
            }
            if let url = take.camera, let camera {
                try await camera.arm(encoder: encoder, url: url, seconds: isTest ? 10 : nil)
            }
            guard !pendingQuit, selection?.resolve(in: InputList.current()) == source else {
                if let camera { _ = await camera.finish(screenFrames: 0) }
                if let capture = systemAudio {
                    _ = try? await capture.finish()
                    systemAudio = nil
                }
                unavailable()
                return
            }
            stats = CaptureStatus()
            originSent = false
            approximateStart = false
            cameraLost = false
            lastFrames = 0; lastSamples = 0
            tick = Date(); lastAudio = tick; lastVideo = tick
            window.orderOut(nil)
            anchor = CMClockGetTime(CMClockGetHostTimeClock()).seconds
            let args = Capture.arguments(for: output, seconds: isTest ? 10 : nil,
                                         source: source.arguments, microphone: take.microphone)
            try writer.start(executable: encoder, arguments: args,
                update: { [weak self] state in self?.acceptProgress(state) },
                exited: { [weak self] code, final in
                    Task { @MainActor in await self?.finish(code, final, take, encoder) }
                })
            session = writer
            updateCameraControls()
            activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled],
                                                              reason: "Recording local video and audio")
            preparing = false
            primary.isEnabled = true
            file = nil
            folder.title = tr("Recordings", "录屏目录")
            primary.title = tr("Stop and save", "停止并保存")
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            indicator = item
            if let b = item.button {
                let icon = Bundle.main.url(forResource: "DiveRecStop", withExtension: "svg")
                    .flatMap { NSImage(contentsOf: $0) }
                icon?.isTemplate = true
                b.image = icon ?? NSImage(systemSymbolName: "stop.circle.fill", accessibilityDescription: nil)
                b.setAccessibilityLabel(tr("Stop and save DiveRec recording", "停止并保存 DiveRec 录屏"))
                b.imagePosition = .imageLeading
                b.contentTintColor = .systemRed
                b.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
                b.target = self
                b.action = #selector(stop)
                b.toolTip = tr("Stop and save", "点按停止并保存录屏")
            }
            refresh()
            startMonitor()
        } catch {
            if let camera { _ = await camera.finish(screenFrames: 0) }
            if let capture = systemAudio { _ = try? await capture.finish(); systemAudio = nil }
            if error is CameraFailure { cameraUnavailable(); return }
            reset(tr("Could not start recording", "无法开始录制"),
                  playback.state == .on
                    ? tr("Check system audio permission and disk space, or turn off system audio and retry.",
                         "请检查系统音频录制权限和磁盘空间，或关闭系统声音后重试。")
                    : error.localizedDescription)
        }
    }

    private func acceptProgress(_ state: CaptureStatus) {
        stats = state
        guard let camera, !originSent, state.inputStart != nil || state.frames > 0 else { return }
        originSent = true
        if let pts = state.inputStart, pts.isFinite, abs(pts - anchor) < 10 {
            camera.setOrigin(pts)
        } else {
            // If the input driver reports relative time, surface that sync is approximate.
            approximateStart = true
            camera.setOrigin(anchor)
        }
    }

    private func startMonitor() {
        timer = Timer.scheduledTimer(timeInterval: 0.4, target: self, selector: #selector(refresh), userInfo: nil, repeats: true)
    }

    @objc private func refresh() {
        if stats.frames != lastFrames { lastFrames = stats.frames; lastVideo = Date() }
        if stats.samples != lastSamples { lastSamples = stats.samples; lastAudio = Date() }
        let n = Int(Date().timeIntervalSince(tick))
        let time = String(format: "%02d:%02d", n / 60, n % 60)
        let stale = Date().timeIntervalSince(lastAudio) > 5 || Date().timeIntervalSince(lastVideo) > 5
        let low = stats.lowSamples >= 20
        let level = stats.lastPeak.isFinite ? String(format: "%.0f dB", stats.lastPeak) : tr("No signal", "无信号")
        if let camera, !cameraLost && !camera.healthy {
            camera.interrupt()
            cameraLost = true
            updateCameraControls()
        }
        updateHeat()
        let advice = heatAdvice
        let inputHint = stale ? tr("Check input", "检查录制") : low ? tr("Low mic", "音量低")
            : stats.ready ? "" : tr("Starting", "启动中")
        let direction = mirrorCamera.state == .on ? tr("Mirrored", "镜像") : tr("Cam", "相机")
        let cameraHint = cameraLost ? tr("Camera lost", "镜头断开") : (camera == nil ? "" : direction)
        let title = [time, advice.hint.isEmpty ? "" : advice.label, cameraHint, inputHint]
            .filter { !$0.isEmpty }.joined(separator: "  ")
        indicator?.button?.title = " \(title)"
        let cameraStatus = cameraLost ? cameraHint : (camera?.quality.rawValue ?? "")
        indicator?.button?.toolTip = [tr("Mic peak \(level)", "麦克风峰值 \(level)"), cameraStatus,
                                      heat.stringValue, tr("Stop and save", "点按停止并保存")]
            .filter { !$0.isEmpty }.joined(separator: " · ")
        heading.stringValue = tr("Recording  \(time)", "正在录制  \(time)")
        if stale {
            detail.stringValue = tr("An input has stalled for 5 seconds. Stop and check the file.",
                                    "音频或画面超过 5 秒没有更新，请停止并检查文件。")
        } else if cameraLost {
            detail.stringValue = tr("Camera interrupted. Screen and audio recording continue.",
                                    "摄像头录制中断，屏幕和声音仍在录制。")
            detail.textColor = .systemOrange
        } else {
            let hint = low ? tr("Speak to check the microphone.", "近 5 秒音量很低。说句话检查麦克风。")
                           : tr("Close this window to keep recording in the menu bar.", "可关闭这个窗口，录制会继续。")
            detail.stringValue = tr("Mic peak  \(level)", "麦克风峰值  \(level)") + "\n" + hint
        }
        if !stats.ready && n > 12 { stop() }
    }

    @objc private func stop() {
        guard let writer = session, !ending else { return }
        ending = true
        updateCameraControls()
        timer?.invalidate()
        primary.isEnabled = false
        heading.stringValue = tr("Saving", "正在保存")
        indicator?.button?.title = tr(" Saving", " 保存中")
        systemAudio?.endInput()
        camera?.stop()
        writer.stop()
    }

    private func finish(_ code: Int32, _ status: CaptureStatus, _ take: TakeFiles, _ encoder: String) async {
        ending = true
        updateCameraControls()
        timer?.invalidate()
        primary.isEnabled = false
        heading.stringValue = tr("Saving…", "正在保存…")
        indicator?.button?.title = tr(" Saving", " 保存中")
        let output = take.screen
        let withSystem = systemAudio != nil
        let audio = AudioFiles(movie: output, separate: take.directory != nil)
        var mixFailed = false
        systemAudio?.endInput()
        if let camera {
            acceptProgress(status)
            let saved = await camera.finish(screenFrames: status.frames)
            cameraLost = cameraLost || !saved
            self.camera = nil
        }
        if let capture = systemAudio {
            do {
                let systemStart = try await capture.finish()
                let offset = AudioFiles.offset(systemStart: systemStart, movieStart: status.inputStart, launch: anchor)
                if code == 0 && status.ready {
                    try await audio.mix(encoder: encoder, offset: offset)
                }
            } catch { mixFailed = true }
            systemAudio = nil
        }
        let screenExists = FileManager.default.fileExists(atPath: output.path)
        if take.directory != nil || screenExists { file = take.directory ?? output }
        updateChoices(InputList.current())
        if interrupted {
            reset(tr("Device disconnected", "录制设备已断开"),
                  tr("Recording stopped. Check the saved file before resuming.", "录制已停止，请检查文件后再重新录制。"))
        } else if code != 0 || !status.ready || !screenExists {
            let reason = status.lastError.isEmpty
                ? tr("Check permissions, devices and free disk space.", "请检查屏幕与麦克风权限、录制设备和可用磁盘空间。")
                : status.lastError
            reset(tr("Recording failed", "录制未正常完成"),
                  reason + (file == nil ? "" : tr("\nA partial file was kept. Check playback.", "\n已保留现场文件，请检查是否能播放。")))
        } else if let directory = take.directory {
            var issues: [String] = []
            if cameraLost {
                issues.append(tr("Camera video may be incomplete.", "摄像头视频可能不完整。"))
            }
            if mixFailed {
                issues.append(tr("Check the system audio file.", "请检查系统声音文件。"))
            }
            if approximateStart {
                issues.append(tr("Check sync in your editor.", "请在剪辑时检查同步。"))
            }
            if let warning = status.warning { issues.append(warning) }
            let summary = withSystem ? tr("Saved two videos and two audio files.", "已保存两份视频和两份独立音频。")
                                     : tr("Saved two videos and the microphone file.", "已保存两份视频和一份麦克风音频。")
            let note = issues.isEmpty ? summary + "\n" + directory.lastPathComponent : issues.joined(separator: " ")
            reset(issues.isEmpty ? tr("Tracks saved", "独立素材已保存") : tr("Check the saved tracks", "请检查录制素材"), note)
            if !issues.isEmpty { detail.textColor = .systemOrange; detail.toolTip = note }
        } else if mixFailed {
            reset(tr("Check system audio", "请检查系统声音"),
                  tr("Could not mix playback. The original mic video was kept. Check any separate audio files.",
                     "系统声音未能混入，已保留原始麦克风视频。请检查同目录中的音频文件。"))
            detail.textColor = .systemOrange
        } else {
            let saved = tr("Recording saved", "已保存录屏")
            let success = withSystem
                ? tr("Saved a mixed MP4 and two M4A files.", "已保存混音 MP4 和两个独立的 M4A 音轨。")
                : tr("Video and microphone tracks saved.", "画面和麦克风音轨已写入。")
            reset(status.warning == nil ? saved : tr("Check the audio", "请检查录音"),
                  (status.warning ?? success) + "\n" + output.lastPathComponent)
            if status.warning != nil { detail.textColor = .systemOrange }
        }
    }
}

// MARK: - Camera setup and thermal feedback
private extension Recorder {
    func updateCameraControls() {
        let enabled = !waiting && cameraMode.state == .on
        cameraMenu.isEnabled = enabled
        qualityMenu.isEnabled = enabled
        preview.isEnabled = enabled && cameraMenu.selectedItem?.representedObject != nil
        // Changing direction doesn't reconfigure the capture session or restart the encoder.
        mirrorCamera.isEnabled = preview.isEnabled || (session != nil && camera != nil && !cameraLost && !ending)
        for label in [cameraLabel, qualityLabel] {
            label.textColor = enabled ? .labelColor : .secondaryLabelColor
        }
    }

    @objc func mirrorChanged(_ sender: NSButton) {
        guard sender.isEnabled, cameraMode.state == .on, !ending else { return }
        mirrorCamera.state = sender.state
        let mirrored = sender.state == .on
        UserDefaults.standard.set(mirrored, forKey: "mirrorCamera")
        camera?.isMirrored = mirrored
        updatePreviewDirection()
    }

    func updatePreviewDirection() {
        guard let layer = previewLayer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.setAffineTransform(mirrorCamera.state == .on ? CGAffineTransform(scaleX: -1, y: 1) : .identity)
        CATransaction.commit()
    }

    @objc nonisolated func thermalChanged() {
        Task { @MainActor in self.updateHeat() }
    }

    func updateHeat() {
        let advice = heatAdvice
        heat.stringValue = [advice.label, advice.hint].filter { !$0.isEmpty }.joined(separator: "  ·  ")
        heat.textColor = advice.urgent ? .systemRed : advice.hint.isEmpty ? .secondaryLabelColor : .systemOrange
        heat.toolTip = heat.stringValue
    }

    func cameraUnavailable() {
        reset(tr("Camera unavailable", "摄像头不可用"),
              tr("Select a connected camera, try 720p, or turn off the camera to record just the screen.",
                 "请重新选择摄像头，尝试 720p，或取消勾选摄像头后只录屏。"))
    }

    func prepareInputs(_ short: Bool) {
        if cameraMode.state == .off { beginCountdown(short) }
        else { Task { await openCamera(for: short) } }
    }

    @objc func showPreview() {
        guard !waiting, cameraMode.state == .on else { return }
        setupURL = nil
        waiting = true
        enableChoices(false)
        primary.isEnabled = false
        Task { await openCamera(for: nil) }
    }

    // nil means preview only, with no recording and no screen or microphone request.
    func openCamera(for short: Bool?) async {
        guard let id = selectedCamera, cameraMenu.selectedItem?.representedObject as? String == id,
              InputList.cameras().contains(where: { $0.id == id }) else { cameraUnavailable(); return }
        preparing = true
        heading.stringValue = tr("Checking camera…", "正在检查摄像头…")
        detail.stringValue = tr("Waiting for the first frame. No video is being saved.", "等待摄像头首帧，此时不会保存画面。")
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: .video)
        }
        guard !pendingQuit else { cameraUnavailable(); return }
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
            permission(tr("Camera", "摄像头"), pane: "Camera")
            return
        }
        let device = CameraCapture(id: id, quality: quality, mirrored: mirrorCamera.state == .on)
        camera = device
        cameraLost = false
        do { try await device.start() }
        catch { cameraUnavailable(); return }
        guard device.healthy, !pendingQuit else { cameraUnavailable(); return }
        preparing = false
        if let short { beginCountdown(short) }
        else { previewCamera(device) }
    }

    func previewCamera(_ device: CameraCapture) {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 448, height: 312),
                            styleMask: [.titled], backing: .buffered, defer: false)
        panel.title = tr("Camera preview", "摄像头预览")
        panel.isReleasedWhenClosed = false
        let view = NSView(frame: NSRect(x: 0, y: 60, width: 448, height: 252))
        let layer = AVCaptureVideoPreviewLayer(session: device.session)
        CameraCapture.disableAutomaticMirroring(layer.connection)
        layer.videoGravity = .resizeAspect
        view.wantsLayer = true
        layer.frame = view.bounds
        view.layer?.addSublayer(layer)
        previewLayer = layer
        updatePreviewDirection()
        let name = NSTextField(labelWithString: quality.title)
        name.frame = NSRect(x: 18, y: 16, width: 178, height: 24)
        let mirror = NSButton(checkboxWithTitle: mirrorCamera.title, target: self, action: #selector(mirrorChanged(_:)))
        mirror.frame = NSRect(x: 200, y: 14, width: 123, height: 32)
        mirror.state = mirrorCamera.state
        mirror.toolTip = mirrorCamera.toolTip
        let done = NSButton(title: tr("Done", "完成"), target: self, action: #selector(closePreview))
        done.bezelStyle = .rounded
        done.frame = NSRect(x: 325, y: 12, width: 106, height: 36)
        done.keyEquivalent = "\r"
        for element in [view, name, mirror, done] { panel.contentView?.addSubview(element) }
        previewPanel = panel
        heading.stringValue = tr("Preview only", "仅预览")
        detail.stringValue = tr("No recording is being saved.", "不会保存预览画面。")
        window.beginSheet(panel) { [weak self] _ in
            guard let self else { return }
            self.previewLayer = nil
            layer.session = nil
            self.previewPanel = nil
            device.stop()
            self.camera = nil
            self.waiting = false
            self.reloadDevices()
        }
    }

    @objc func closePreview() {
        if let panel = previewPanel { window.endSheet(panel) }
    }
}
