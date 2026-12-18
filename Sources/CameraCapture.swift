import AVFoundation
import Accelerate
import CoreMedia
import CoreVideo

// One video-only session for preview or recording. No preview frames go to disk.
// Device start/stop and frame delivery have different queues so a blocked encoder
// cannot block the screen/mic helper or keep a disconnected camera open.
// Shared health flags use lock. The mutable capture graph belongs to deviceQueue,
// and the writer, pending frames and freeze flag belong to frames.
final class CameraCapture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let id: String
    let quality: CameraQuality
    let session = AVCaptureSession()
    private let deviceQueue = DispatchQueue(label: "DiveRec.cameraDevice", qos: .userInitiated)
    private let frames = DispatchQueue(label: "DiveRec.cameraFrames", qos: .userInitiated,
                                       autoreleaseFrequency: .workItem)
    private let first = DispatchSemaphore(value: 0)
    private let output = AVCaptureVideoDataOutput()
    private let lock = NSLock()
    private var lastArrival: Double?
    private var broken = false
    private var stopped = false
    private var mirrorFrames: Bool
    // Only touched on the frame queue.
    private var writer: CameraWriter?
    private var frozen = false

    init(id: String, quality: CameraQuality, mirrored: Bool) {
        self.id = id
        self.quality = quality
        self.mirrorFrames = mirrored
    }

    // The UI can change direction mid-take. Read the setting once per frame so
    // luminance and chroma always have the same orientation.
    var isMirrored: Bool {
        get { lock.withLock { mirrorFrames } }
        set { lock.withLock { mirrorFrames = newValue } }
    }

    var healthy: Bool {
        lock.withLock {
            guard let lastArrival, !broken, !stopped else { return false }
            return ProcessInfo.processInfo.systemUptime - lastArrival < 2
        }
    }

    private func configure() throws {
        guard let device = AVCaptureDevice(uniqueID: id), device.hasMediaType(.video),
              device.isConnected else { throw CameraFailure.device }
        let input = try AVCaptureDeviceInput(device: device)
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        guard session.canAddInput(input) else { throw CameraFailure.device }
        session.addInput(input)
        guard session.canAddOutput(output) else { throw CameraFailure.device }
        session.addOutput(output)
        // Request a native 16:9 format. Never silently change cameras or upscale a 720p device.
        let matches = device.formats.filter { format in
            let size = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            return size.width == quality.width && size.height == quality.height &&
                format.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= 30.01 && $0.maxFrameRate >= 29.9 }
        }
        guard let format = matches.first(where: {
            CMFormatDescriptionGetMediaSubType($0.formatDescription) == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        }) ?? matches.first else { throw CameraFailure.format }
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }
        device.activeFormat = format
        if let range = format.videoSupportedFrameRateRanges.first(where: {
            $0.minFrameRate <= 30.01 && $0.maxFrameRate >= 29.9
        }) {
            let interval = CMTime(value: 1, timescale: 30)
            let rate = range.maxFrameRate < 30 ? range.minFrameDuration :
                (range.minFrameRate > 30 ? range.maxFrameDuration : interval)
            device.activeVideoMinFrameDuration = rate
            device.activeVideoMaxFrameDuration = rate
        }
        guard output.availableVideoPixelFormatTypes.contains(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)
        else { throw CameraFailure.format }
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: frames)
        Self.disableAutomaticMirroring(output.connection(with: .video))
    }

    // Both paths start with the original image, including on cameras that
    // automatically mirror their preview. We apply the user's choice once.
    static func disableAutomaticMirroring(_ connection: AVCaptureConnection?) {
        guard let connection, connection.isVideoMirroringSupported else { return }
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = false
    }

    func start() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            deviceQueue.async { [self] in
                do {
                    try configure()
                    session.startRunning()
                    guard session.isRunning, first.wait(timeout: .now() + 5) == .success, healthy else {
                        throw CameraFailure.firstFrame
                    }
                    continuation.resume()
                } catch {
                    stop()
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    // Copy active NV12 rows only. Some cameras add stride padding at every row.
    func packed(_ image: CVPixelBuffer) throws -> Data {
        let mirrored = isMirrored
        guard CVPixelBufferGetPixelFormatType(image) == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
              CVPixelBufferGetWidth(image) == quality.width, CVPixelBufferGetHeight(image) == quality.height,
              CVPixelBufferGetPlaneCount(image) == 2,
              CVPixelBufferLockBaseAddress(image, .readOnly) == kCVReturnSuccess else {
            throw CameraFailure.format
        }
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        let width = quality.width
        var bytes = Data(count: width * quality.height * 3 / 2)
        try bytes.withUnsafeMutableBytes { buffer in
            guard var destination = buffer.baseAddress else { throw CameraFailure.format }
            for plane in 0...1 {
                let rows = quality.height / (plane + 1)
                let stride = CVPixelBufferGetBytesPerRowOfPlane(image, plane)
                guard stride >= width, CVPixelBufferGetHeightOfPlane(image, plane) == rows,
                      let source = CVPixelBufferGetBaseAddressOfPlane(image, plane) else {
                    throw CameraFailure.format
                }
                if mirrored {
                    // Reflect directly into the encoder buffer. NV12 chroma is
                    // interleaved, so reverse 16-bit CbCr pairs, never the bytes.
                    let columns = vImagePixelCount(plane == 0 ? width : width / 2)
                    var input = vImage_Buffer(data: source, height: vImagePixelCount(rows),
                                              width: columns, rowBytes: stride)
                    var output = vImage_Buffer(data: destination, height: vImagePixelCount(rows),
                                               width: columns, rowBytes: width)
                    let flags = vImage_Flags(kvImageDoNotTile)
                    let result = plane == 0
                        ? vImageHorizontalReflect_Planar8(&input, &output, flags)
                        : vImageHorizontalReflect_Planar16U(&input, &output, flags)
                    guard result == kvImageNoError else { throw CameraFailure.format }
                } else if stride == width {
                    memcpy(destination, source, width * rows)
                } else {
                    for row in 0..<rows {
                        memcpy(destination.advanced(by: row * width), source.advanced(by: row * stride), width)
                    }
                }
                destination = destination.advanced(by: width * rows)
            }
        }
        return bytes
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard !frozen, sample.isValid, sample.dataReadiness == .ready,
              let image = sample.imageBuffer, let clock = session.synchronizationClock else { return }
        let timestamp = CMSyncConvertTime(sample.presentationTimeStamp, from: clock, to: CMClockGetHostTimeClock())
        guard timestamp.isNumeric, CVPixelBufferGetWidth(image) == quality.width,
              CVPixelBufferGetHeight(image) == quality.height else { return }
        let initial = lock.withLock {
            let initial = lastArrival == nil
            lastArrival = ProcessInfo.processInfo.systemUptime
            return initial
        }
        if initial { first.signal() }
        guard let writer else { return }
        do { try writer.append(packed(image), at: timestamp.seconds) }
        catch { interrupt() }
    }

    func arm(encoder: String, url: URL, seconds: Int?) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            frames.async { [self] in
                do {
                    guard healthy, !frozen else { throw CameraFailure.device }
                    writer = try CameraWriter(encoder: encoder, output: url, quality: quality, seconds: seconds)
                    continuation.resume()
                } catch { continuation.resume(throwing: error) }
            }
        }
    }

    func setOrigin(_ hostTime: Double) {
        frames.async { [self] in
            do { try writer?.setOrigin(hostTime) } catch { interrupt() }
        }
    }

    func interrupt() {
        let notify = lock.withLock {
            guard !broken, !stopped else { return false }
            broken = true
            return true
        }
        guard notify else { return }
        stop()
        frames.async { [self] in writer?.finish(screenFrames: nil, interrupted: true) }
    }

    func stop() {
        let close = lock.withLock {
            if stopped { return false }
            stopped = true
            return true
        }
        guard close else { return }
        frames.async { [self] in frozen = true }
        deviceQueue.async { [self] in
            output.setSampleBufferDelegate(nil, queue: nil)
            if session.isRunning { session.stopRunning() }
        }
    }

    func finish(screenFrames: Int) async -> Bool {
        stop()
        return await withCheckedContinuation { continuation in
            frames.async { [self] in
                let interrupted = lock.withLock { broken }
                let ok = writer?.finish(screenFrames: screenFrames, interrupted: interrupted) ?? false
                writer = nil
                continuation.resume(returning: ok)
            }
        }
    }
}
