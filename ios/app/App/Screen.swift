import CoreMedia
import UIKit
#if targetEnvironment(simulator)

/// A simulator cannot capture its screen. This draws a chat with the window on it, as an iPhone would give it. Every 8 seconds there is a new message.
@MainActor
final class Screen {
    static let isSupported = true
    var ended: (Error?) -> Void = { _ in }
    var window: FloatingWindow?, isTesting = false
    private var timer: Timer?, tick = 0

    func start(frame: @escaping (CVPixelBuffer) -> Void) async throws {
        timer = .scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.draw().map(frame) } }
    }

    func stop() { timer?.invalidate(); timer = nil }

    private func draw() -> CVPixelBuffer? {
        tick += 1
        let size = CGSize(width: 1284, height: 2778), place = CGRect(x: 30, y: 900, width: 1224, height: 918)
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, Int(size.width), Int(size.height), kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
        guard let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                      bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(context)
        defer { UIGraphicsPopContext() }
        (isTesting ? Trial.behind : UIColor(white: 0.08, alpha: 1)).setFill()
        UIRectFill(CGRect(origin: .zero, size: size))
        if !isTesting {
            let chat = ["كيفك يا زلمة شو الأخبار", "كس امك على هالحكي", "طيب خلينا نطلع نتعشى", "what the fuck bro", "منيوك هالشب مش طبيعي", "ok see you at the class"]
            for n in 0..<16 {
                chat[(n + tick / 80) % chat.count].draw(at: CGPoint(x: 90, y: 260 + n * 140), withAttributes: [.font: UIFont.systemFont(ofSize: 51), .foregroundColor: UIColor.white])
            }
        }
        guard let window, !window.isFlat else { return buffer }
        (isTesting ? Trial.own : UIColor(cgColor: .hex(0x1C1C1E))).setFill()
        UIRectFill(place)
        UIColor(cgColor: .hex(Picture.border)).setStroke()
        let edge = UIBezierPath(roundedRect: place.insetBy(dx: 4.5, dy: 4.5), cornerRadius: 40)
        edge.lineWidth = 9
        edge.stroke()
        return buffer
    }
}
#else
import ScreenCaptureKit

/// The whole screen, whatever app is in front. The person allows it in a sheet of iOS, each time. Nothing is stored or sent.
@MainActor
final class Screen {
    static var isSupported: Bool { if #available(iOS 27, *) { SCContentSharingPicker.shared.isAvailable } else { false } }
    var ended: (Error?) -> Void = { _ in }
    var window: FloatingWindow?, isTesting = false  // only for the simulator
    private var capture: Any?

    func start(frame: @escaping (CVPixelBuffer) -> Void) async throws {
        guard #available(iOS 27, *) else { return }
        let capture = Capture(frame: frame) { [weak self] error in Task { @MainActor in self?.ended(error) } }
        self.capture = capture
        try await capture.start()
    }

    func stop() {
        guard #available(iOS 27, *) else { return }
        (capture as? Capture)?.stop()
        capture = nil
    }
}

@available(iOS 27, *)
private final class Capture: NSObject, SCContentSharingPickerObserver, SCStreamOutput, SCStreamDelegate {
    private let picker = SCContentSharingPicker.shared
    private let frame: (CVPixelBuffer) -> Void, ended: (Error?) -> Void
    private let lock = NSLock()
    private var answer: CheckedContinuation<SCContentFilter, Error>?
    private var stream: SCStream?

    init(frame: @escaping (CVPixelBuffer) -> Void, ended: @escaping (Error?) -> Void) {
        self.frame = frame
        self.ended = ended
    }

    @MainActor func start() async throws {
        picker.add(self)
        picker.isActive = true
        let filter = try await withCheckedThrowingContinuation {
            answer = $0
            picker.present()
        }
        let configuration = SCStreamConfiguration(), size = UIScreen.main.nativeBounds.size
        configuration.width = Int(size.width)
        configuration.height = Int(size.height)
        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: DispatchQueue(label: "satr.frames", qos: .userInitiated))
        self.stream = stream
        try await stream.startCapture()
    }

    func stop() {
        reply(.failure(CancellationError()))
        picker.remove(self)
        picker.isActive = false
        stream?.stopCapture { _ in }
        stream = nil
    }

    /// iOS sometimes gives two answers for one tap, and a continuation takes only one.
    private func reply(_ result: Result<SCContentFilter, Error>) {
        lock.withLock { defer { answer = nil }; return answer }?.resume(with: result)
    }

    func contentSharingPicker(_: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for _: SCStream?) { reply(.success(filter)) }
    func contentSharingPicker(_: SCContentSharingPicker, didCancelFor _: SCStream?) { reply(.failure(CancellationError())) }
    func contentSharingPickerStartDidFailWithError(_ error: Error) { reply(.failure(error)) }
    func stream(_: SCStream, didStopWithError error: Error) { ended(error) }

    func stream(_: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        if type == .screen, let buffer = sample.imageBuffer { frame(buffer) }  // a frame without a picture says that nothing changed
    }
}
#endif
