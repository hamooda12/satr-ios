import AVKit
import SwiftUI

/// A picture in picture window, the only thing that an iPhone app can show above others. It cannot be touched, and iOS places it.
@MainActor
final class FloatingWindow: NSObject, @preconcurrency AVPictureInPictureControllerDelegate {
    /// Ways to keep the picture out of what the app captures. If one works, the window can show what is under it. Which one does, only a real iPhone tells.
    enum Veil: String, CaseIterable { case plain, video, mask, field }

    static var isSupported: Bool { AVPictureInPictureController.isPictureInPictureSupported() }

    let source = UIView()  // the place in the app where the window comes from
    var closed: () -> Void = {}
    private(set) var veil = Veil.plain
    private let content = AVPictureInPictureVideoCallViewController(), pane = Pane()
    private var controller: AVPictureInPictureController?
    private var failure: String?, isOpening = false

    struct Failure: LocalizedError { var errorDescription: String? }

    override init() {
        super.init()
        content.view.backgroundColor = .clear
        content.view.isOpaque = false
        pane.frame = content.view.bounds
        pane.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        content.view.addSubview(pane)
        fold(false)
    }

    /// Folded to almost nothing, so that what is under it can be seen.
    func fold(_ flat: Bool) {
        isFlat = flat
        content.preferredContentSize = CGSize(width: 400, height: flat ? 1 : 300)
    }
    private(set) var isFlat = false
    var size: CGSize { content.view.bounds.size }

    func open() async throws {
        try AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)  // without it iOS does not open the window; what plays goes on
        try AVAudioSession.sharedInstance().setActive(true)
        let controller = AVPictureInPictureController(contentSource: .init(activeVideoCallSourceView: source, contentViewController: content))
        controller.delegate = self
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        self.controller = controller
        // iOS refuses it, often without a word, until the app is in front again after the sheet for the capture. So ask more than once.
        failure = nil
        isOpening = false
        for _ in 0..<20 {
            try await Task.sleep(for: .milliseconds(400))
            if controller.isPictureInPictureActive { return }
            if !isOpening, controller.isPictureInPicturePossible, source.window?.windowScene?.activationState == .foregroundActive { controller.startPictureInPicture() }
        }
        let state = source.window?.windowScene?.activationState.rawValue ?? -9
        throw Failure(errorDescription: "window: did not open, \(failure ?? "no reason given"), possible \(controller.isPictureInPicturePossible), opening \(isOpening), scene \(state)")
    }

    func close() {
        controller?.stopPictureInPicture()
        controller = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Nil empties the window: then only its border is left.
    func show(_ image: CGImage?, veil: Veil? = nil) {
        self.veil = veil ?? self.veil
        pane.show(image, self.veil)
    }

    func pictureInPictureControllerWillStartPictureInPicture(_: AVPictureInPictureController) { isOpening = true }
    func pictureInPictureController(_: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        let error = error as NSError
        failure = "\(error.domain) \(error.code) \(error.localizedFailureReason ?? error.localizedDescription)"
        isOpening = false
    }

    func pictureInPictureControllerDidStopPictureInPicture(_: AVPictureInPictureController) { closed() }
}

/// What is in the window: one picture, held by a layer that depends on the veil.
private final class Pane: UIView {
    private let picture = CALayer()
    private let video = AVSampleBufferDisplayLayer(), shield = AVSampleBufferDisplayLayer()
    private let field = UITextField()
    private lazy var canvas = field.subviews.first?.layer

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        layer.borderColor = .hex(Picture.border)
        layer.borderWidth = 3
        picture.contentsGravity = .resizeAspect
        for layer in [video, shield] {
            layer.preventsCapture = true
            layer.videoGravity = .resizeAspect
        }
        shield.videoGravity = .resize
        field.isSecureTextEntry = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in [picture, video, shield, canvas] { layer?.frame = bounds }
        CATransaction.commit()
    }

    func show(_ image: CGImage?, _ veil: FloatingWindow.Veil) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let image else {
            for layer in [picture, video, canvas] { layer?.removeFromSuperlayer() }
            return
        }
        let holder = veil == .field ? canvas : layer, shown = veil == .video ? video : picture
        if veil == .field, let canvas, canvas.superlayer !== layer { layer.addSublayer(canvas) }
        if shown.superlayer !== holder {
            for layer in [picture, video] { layer.removeFromSuperlayer() }
            holder?.addSublayer(shown)
        }
        if veil == .video { return video.play(image) }
        picture.contents = image
        picture.mask = veil == .mask ? shield : nil
        if veil == .mask, let black = CGContext.pixels(16, 12)?.makeImage() { shield.play(black) }
    }
}

private extension AVSampleBufferDisplayLayer {
    /// Shows a picture as a video of one frame.
    func play(_ image: CGImage) {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, image.width, image.height, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
        guard let buffer else { return }
        CVPixelBufferLockBaseAddress(buffer, [])
        CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: image.width, height: image.height, bitsPerComponent: 8,
                  bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?
            .draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        CVPixelBufferUnlockBaseAddress(buffer, [])
        guard let format = try? CMVideoFormatDescription(imageBuffer: buffer),
              let sample = try? CMSampleBuffer(imageBuffer: buffer, formatDescription: format, sampleTiming: .invalid) else { return }
        sample.sampleAttachments[0][.displayImmediately] = true
        if sampleBufferRenderer.status == .failed { sampleBufferRenderer.flush() }
        sampleBufferRenderer.enqueue(sample)
    }
}

/// The place of the window in the app.
struct WindowSource: UIViewRepresentable {
    let window: FloatingWindow
    func makeUIView(context: Context) -> UIView { window.source }
    func updateUIView(_: UIView, context: Context) {}
}
