import AVFoundation
import ScaleCore
import UIKit

/// Points the camera at the scale and reads every frame it has time for.
final class Camera: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    enum Access { case unknown, yes, no }
    @MainActor @Published private(set) var access = Access.unknown
    /// What's on the display now. Its corners are in pixels of a `size` picture.
    @MainActor @Published private(set) var reading: Reading?
    @MainActor @Published private(set) var progress = 0.0
    /// The number that held, in tenths of a kilo.
    @MainActor @Published private(set) var settled: Int?
    @MainActor @Published private(set) var size = CGSize(width: 1080, height: 1920)

    let session = AVCaptureSession()
    static let zooms = 2.0...10.0

    // Everything below belongs to the queue.
    private let queue = DispatchQueue(label: "camera", qos: .userInitiated)
    private var device: AVCaptureDevice?
    private var settle = Settle()
    private var paused = false
    private var lastSeen = 0.0
    private var exposedAt = CGPoint(x: 0.5, y: 0.5)

    /// The drawn scale, in the simulator.
    @MainActor @Published private(set) var drawing: UIImage?

    @MainActor func start(zoom: Double) async {
        if Demo.on { await demo(); return }
        access = await AVCaptureDevice.requestAccess(for: .video) ? .yes : .no
        guard access == .yes else { return }
        queue.async { [self] in
            if device == nil { setUp() }
            set(zoom: zoom)
            if !session.isRunning { session.startRunning() }
        }
    }
    /// Climbs like a real scale, then holds.
    @MainActor private func demo() async {
        access = .yes
        for tenths in [312, 598, 705, 731] + Array(repeating: Demo.shows, count: 40) {
            guard settled == nil, !Task.isCancelled else { return }
            let image = Demo.picture(tenths), gray = Demo.gray(image)
            drawing = image
            queue.async { [self] in if !paused { look(at: gray, ProcessInfo.processInfo.systemUptime) } }
            try? await Task.sleep(for: .milliseconds(120))
        }
    }
    func stop() { queue.async { [self] in if session.isRunning { session.stopRunning() } } }

    @MainActor func again() {
        settled = nil; progress = 0; reading = nil
        queue.async { [self] in settle = Settle(); paused = false }
    }

    /// Stops reading while you type.
    @MainActor func hold(_ on: Bool) {
        guard settled == nil else { return }
        progress = 0
        queue.async { [self] in settle = Settle(); paused = on }
    }

    func zoom(_ to: Double) { queue.async { [self] in set(zoom: to) } }

    private func setUp() {
        // The wide camera by itself: the combined ones can jump to another lens while you aim.
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: camera) else { return }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .hd1920x1080
        guard session.canAddInput(input) else { return }
        session.addInput(input)
        let output = AVCaptureVideoDataOutput()
        // The first plane of this format is already the grey picture.
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        if let c = output.connection(with: .video), c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
        if (try? camera.lockForConfiguration()) != nil {
            // Keeps refocusing by itself, as fast as it can, on the middle.
            if camera.isSmoothAutoFocusSupported { camera.isSmoothAutoFocusEnabled = false }
            if camera.isFocusPointOfInterestSupported { camera.focusPointOfInterest = CGPoint(x: 0.5, y: 0.5) }
            if camera.isFocusModeSupported(.continuousAutoFocus) { camera.focusMode = .continuousAutoFocus }
            camera.unlockForConfiguration()
        }
        expose(camera, at: exposedAt)
        device = camera
    }

    private func set(zoom: Double) {
        guard let device, (try? device.lockForConfiguration()) != nil else { return }
        device.videoZoomFactor = min(max(zoom, Self.zooms.lowerBound), Self.zooms.upperBound, device.activeFormat.videoMaxZoomFactor)
        device.unlockForConfiguration()
    }

    /// A lit display on black glass washes out, unless the light is measured on the display.
    private func expose(_ device: AVCaptureDevice, at p: CGPoint) {
        guard device.isExposurePointOfInterestSupported, device.isExposureModeSupported(.continuousAutoExposure), (try? device.lockForConfiguration()) != nil else { return }
        device.exposurePointOfInterest = p
        device.exposureMode = .continuousAutoExposure
        device.unlockForConfiguration()
        exposedAt = p
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard !paused, let image = buffer.imageBuffer, let gray = Self.gray(image) else { return }
        look(at: gray, buffer.presentationTimeStamp.seconds)
    }

    private func look(at gray: Gray, _ time: Double) {
        let seen = Reader.read(gray)
        let done = settle.add(seen?.tenths, at: time)
        if done != nil { paused = true }
        if let seen {
            lastSeen = time
            // The camera's own axes: it lies on its side when the phone is upright.
            let p = CGPoint(x: seen.quad.center.y / Double(gray.height), y: 1 - seen.quad.center.x / Double(gray.width))
            if let device, hypot(p.x - exposedAt.x, p.y - exposedAt.y) > 0.12 { expose(device, at: p) }
        }
        // Holds the outline through a frame or two that can't be read.
        let gone = time - lastSeen > 0.4, progress = settle.progress, size = CGSize(width: gray.width, height: gray.height)
        Task { @MainActor in
            guard settled == nil else { return }
            self.size = size
            if seen != nil || gone { reading = seen }
            self.progress = progress
            if let done { settled = done }
        }
    }

    private static func gray(_ image: CVPixelBuffer) -> Gray? {
        CVPixelBufferLockBaseAddress(image, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(image, 0) else { return nil }
        let w = CVPixelBufferGetWidthOfPlane(image, 0), h = CVPixelBufferGetHeightOfPlane(image, 0), row = CVPixelBufferGetBytesPerRowOfPlane(image, 0)
        guard w > 1, h > 1 else { return nil }
        let pixels = [UInt8](unsafeUninitializedCapacity: w * h) { to, count in
            for y in 0..<h { memcpy(to.baseAddress! + y * w, base + y * row, w) }
            count = w * h
        }
        return Gray(width: w, height: h, pixels: pixels)
    }
}
