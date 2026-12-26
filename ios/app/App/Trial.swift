import SwiftUI

/// The trial of the window over other apps: opens it, finds out what this iPhone allows, and covers words from then on.
@MainActor
final class Trial: ObservableObject {
    enum State { case off, starting, testing, under, beside }

    static let behind = UIColor(cgColor: .hex(0x00B050)), own = UIColor(cgColor: .hex(0xFF00C8))  // the app and the window while they are tested
    static var isSupported: Bool { FloatingWindow.isSupported && Screen.isSupported }

    @Published private(set) var state = State.off
    @Published private(set) var problem: String?
    @AppStorage("report") var report = ""  // kept, in case iOS ends the app while another is in front
    let window = FloatingWindow()
    private let screen = Screen()
    private var follower: Follower?
    private var facts: [String] = []
    private var writer: Task<Void, Never>?

    func start() async {
        guard state == .off else { return stop() }
        state = .starting
        problem = nil
        facts = ["Satr \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? ""), iOS \(UIDevice.current.systemVersion), \(Self.model)"]
        do {
            guard let reader = await Task.detached(operation: { Reader(words: Bundle.main.url(forResource: "words", withExtension: "js")) }).value
            else { throw FloatingWindow.Failure(errorDescription: "no words") }
            let window = window
            let follower = Follower(reader: reader, fold: { flat in DispatchQueue.main.async { window.fold(flat) } }) { image in DispatchQueue.main.async { window.show(image) } }
            self.follower = follower
            screen.window = window
            screen.ended = { [weak self] in self?.stop($0) }
            window.closed = { [weak self] in self?.stop() }
            try await screen.start { follower.feed($0) }
            facts.append("capture started")
            try await window.open()
            facts.append("window opened, \(Int(window.size.width))x\(Int(window.size.height))")
            state = .testing
            screen.isTesting = true
            let folds = try await test(follower)
            screen.isTesting = false
            window.show(nil)
            follower.place = folds ? .under : .beside
            follower.start()
            state = folds ? .under : .beside
            writer = Task { [weak self] in
                while !Task.isCancelled {
                    self?.write()
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        } catch { stop(error) }
    }

    func stop(_ error: Error? = nil) {
        guard state != .off else { return }
        state = .off
        if let error, !(error is CancellationError) {
            problem = error.localizedDescription
            facts.append("ended: \((error as NSError).domain) \((error as NSError).code) \(error.localizedDescription)")
        }
        write()
        writer?.cancel()
        follower?.stop()
        follower = nil
        window.closed = {}
        window.fold(false)
        window.close()
        screen.isTesting = false
        screen.stop()
    }

    func moved(behind: Bool) { follower?.behind = behind }

    /// While the app is green all over and the window pink: does the green come through when the window is folded, and how long does that take?
    private func test(_ follower: Follower) async throws -> Bool {
        window.show(Self.own.image)
        var place: CGRect?, picture: Picture?
        for _ in 0..<40 {
            try await wait(100)
            picture = follower.next() ?? picture
            place = picture?.window()
            if place != nil { break }
        }
        guard let picture else { throw FloatingWindow.Failure(errorDescription: "no picture of the screen") }
        facts.append("picture \(picture.width)x\(picture.height), \(follower.frames) frames")
        guard place != nil else {
            facts.append("the window is not in the picture, middle \(hex(picture.colour(of: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))))")
            return false
        }
        try await wait(800)  // until it has stopped moving
        guard let place = follower.next()?.window() ?? place else { return false }
        facts.append("window at \(Int(place.minX)),\(Int(place.minY)) \(Int(place.width))x\(Int(place.height))")
        window.show(nil)
        try await wait(500)
        facts.append("empty: \(hex(follower.next()?.colour(of: place) ?? -1))")
        window.show(Self.own.image)
        try await wait(500)

        var folds = true
        for flat in [true, false] {
            let start = Date()
            window.fold(flat)
            var done = false, colour = -1
            while !done, Date().timeIntervalSince(start) < 2 {
                try await wait(20)
                if let picture = follower.next() {
                    colour = picture.colour(of: place)
                    done = near(colour, flat ? Self.behind : Self.own)
                }
            }
            facts.append("\(flat ? "folded" : "opened"): \(done ? "\(Int(Date().timeIntervalSince(start) * 1000)) ms" : "no, \(hex(colour))")")
            folds = folds && done
        }
        return folds
    }

    private func wait(_ ms: Int) async throws {
        try await Task.sleep(for: .milliseconds(ms))
        if state == .off { throw CancellationError() }
    }

    private func write() {
        report = (facts + ["window shows what is \(follower?.place == .under ? "under" : "beside") it", "frames: \(follower?.frames ?? 0)"]
            + (follower?.report ?? [])).joined(separator: "\n")
    }

    private func near(_ colour: Int, _ wanted: UIColor) -> Bool {
        let want = Picture(wanted.image, 1, 1)?.colour(of: CGRect(x: 0, y: 0, width: 1, height: 1)) ?? 0
        return colour >= 0 && [16, 8, 0].allSatisfy { abs((colour >> $0 & 255) - (want >> $0 & 255)) < 70 }
    }

    private func hex(_ colour: Int) -> String { colour < 0 ? "no picture" : String(format: "#%06X", colour) }

    private static let model: String = {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }()
}

private extension UIColor {
    var image: CGImage {
        let context = CGContext.pixels(16, 12)!
        context.setFillColor(cgColor)
        context.fill(CGRect(x: 0, y: 0, width: 16, height: 12))
        return context.makeImage()!
    }
}

/// Its part of the app's page.
struct TrialView: View {
    @StateObject private var trial = Trial()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("window").font(.headline)
                Text("window_text").font(.subheadline).foregroundStyle(Color.soft)
            }
            HStack(spacing: 12) {
                WindowSource(window: trial.window).frame(width: 64, height: 48).background(Color.stitch.opacity(0.3), in: .rect(cornerRadius: 6))
                Button { Task { await trial.start() } } label: {
                    Text(trial.state == .off ? "window_open" : "window_close").fontWeight(.semibold).frame(maxWidth: .infinity, minHeight: 50)
                        .background(Color.button, in: .rect(cornerRadius: 8)).foregroundStyle(Color.onButton)
                }
            }
            if trial.state == .under || trial.state == .beside { Text(trial.state == .under ? "window_under" : "window_beside") }
            if let problem = trial.problem { Text("window_problem \(problem)").foregroundStyle(Color.thread) }
            if !trial.report.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: trial.report).font(.caption.monospaced()).textSelection(.enabled).accessibilityIdentifier("report")
                    ShareLink("window_share", item: trial.report).font(.subheadline)
                }
                .environment(\.layoutDirection, .leftToRight)
            }
        }
        .fullScreenCover(isPresented: .constant(trial.state == .testing)) {
            Text("window_testing").font(.title2.bold()).foregroundStyle(.white).padding(.top, 60)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(Color(uiColor: Trial.behind).ignoresSafeArea())
        }
        .transaction { $0.disablesAnimations = true }
        .onChange(of: phase) { _, now in trial.moved(behind: now == .background) }
    }
}
