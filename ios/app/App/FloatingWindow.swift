import AVKit
import SwiftUI

/// A picture in picture window, the only thing that an iPhone app can show above others. It cannot be touched, and iOS places it.
@MainActor
final class FloatingWindow: NSObject, @preconcurrency AVPictureInPictureControllerDelegate {
    static var isSupported: Bool { AVPictureInPictureController.isPictureInPictureSupported() }

    let source = UIView()  // the place in the app where the window comes from
    var closed: () -> Void = {}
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

    /// Folded to almost nothing, so that what is under it can be captured. iOS puts a grey wall behind a window, so keeping it out of the capture shows nothing.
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
    func show(_ image: CGImage?) { pane.show(image) }

    func pictureInPictureControllerWillStartPictureInPicture(_: AVPictureInPictureController) { isOpening = true }
    func pictureInPictureController(_: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        let error = error as NSError
        failure = "\(error.domain) \(error.code) \(error.localizedFailureReason ?? error.localizedDescription)"
        isOpening = false
    }

    func pictureInPictureControllerDidStopPictureInPicture(_: AVPictureInPictureController) { closed() }
}

/// What is in the window: one picture in a border.
private final class Pane: UIView {
    private let picture = CALayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        layer.borderColor = .hex(Picture.border)
        layer.borderWidth = 3
        picture.contentsGravity = .resizeAspect
        layer.addSublayer(picture)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        still { picture.frame = bounds }
    }

    func show(_ image: CGImage?) { still { picture.contents = image } }

    private func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}

/// The place of the window in the app.
struct WindowSource: UIViewRepresentable {
    let window: FloatingWindow
    func makeUIView(context: Context) -> UIView { window.source }
    func updateUIView(_: UIView, context: Context) {}
}
