import CoreGraphics
import CoreVideo
import Foundation
import VideoToolbox

/// Follows the screen. What changed is blurred at once, and shown again with its words covered when it has been read,
/// so nothing is ever shown before it was read.
final class Follower {
    enum Place { case under, beside }  // what the window shows: what it covers, or what is next to it

    var place = Place.beside
    var behind = false  // another app is in front
    private(set) var log: [String: Pace] = [:]
    private(set) var frames = 0

    struct Pace {
        var count = 0, ms = 0, lines = 0, marks = 0, failure: String?
    }

    private let reader: Reader
    private let show: (CGImage) -> Void
    private let queue = DispatchQueue(label: "satr.follower", qos: .userInitiated)
    private let lock = NSLock()
    private var timer: DispatchSourceTimer?
    private var latest: CVPixelBuffer?
    private var picture: Picture?
    private var region = CGRect.null, cells: Picture?, since = 0.0, isRead = false

    init(reader: Reader, show: @escaping (CGImage) -> Void) {
        self.reader = reader
        self.show = show
    }

    func feed(_ buffer: CVPixelBuffer) {
        lock.withLock { latest = buffer; frames += 1 }
    }

    /// The newest frame, once. The buffer goes back to the capture as soon as it is copied.
    func next() -> Picture? {
        lock.withLock { defer { latest = nil }; return latest }.flatMap(Picture.init)
    }

    func start() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: 0.1)
        timer.setEventHandler { [weak self] in autoreleasepool { self?.step(at: Date.timeIntervalSinceReferenceDate) } }
        timer.resume()
        self.timer = timer
    }

    func stop() { timer?.cancel(); timer = nil }

    func step(at now: Double) {
        if let picture = next() {
            self.picture = picture
            if changed(picture) { blur(at: now) }
        }
        guard !isRead, now - since > 0.15, let image = picture?.crop(region), let covered = read(image) else { return }
        // The screen may have moved on while this was read.
        if let picture = next() {
            self.picture = picture
            if changed(picture) { return blur(at: Date.timeIntervalSinceReferenceDate) }
        }
        isRead = true
        show(covered)
    }

    /// Compares small versions, so that a blinking cursor does not count.
    private func changed(_ picture: Picture) -> Bool {
        guard let window = picture.window() else { return false }  // it is being moved, or something is in front of it
        let region = place == .under ? window : picture.beside(window)
        guard !region.isNull, let cells = picture.small(region) else { return false }
        if let old = self.cells, abs(region.minX - self.region.minX) < 4, abs(region.minY - self.region.minY) < 4,
           abs(region.height - self.region.height) < 4, !cells.differs(from: old) { return false }
        self.region = region
        self.cells = cells
        return true
    }

    private func blur(at now: Double) {
        since = now
        isRead = false
        if let image = cells?.image { show(image) }
    }

    private func read(_ image: CGImage) -> CGImage? {
        let where_ = behind ? "behind" : "front", processorOnly = slower(where_)
        let key = "\(where_) \(processorOnly ? "cpu" : "auto")", start = Date()
        var pace = log[key] ?? Pace()
        defer { lock.withLock { log[key] = pace } }
        do {
            let result = try reader.read(image, processorOnly: processorOnly)
            pace.count += 1
            pace.ms += Int(Date().timeIntervalSince(start) * 1000)
            pace.lines += result.lines
            pace.marks += result.marks.count
            return Reader.cover(image, result.marks)
        } catch {
            pace.failure = "\((error as NSError).domain) \((error as NSError).code)"
            return nil
        }
    }

    /// Reads twice each way, then the way that was faster here: iOS does not promise the neural engine to an app in the background.
    private func slower(_ where_: String) -> Bool {
        let auto = log["\(where_) auto"] ?? Pace(), cpu = log["\(where_) cpu"] ?? Pace()
        if auto.failure != nil { return true }
        if auto.count < 2 { return false }
        if cpu.failure != nil { return false }
        if cpu.count < 2 { return true }
        return auto.lines == 0 && cpu.lines > 0 || cpu.ms / cpu.count < auto.ms / auto.count
    }

    var report: [String] {
        lock.withLock { log }.sorted { $0.key < $1.key }.map { key, pace in
            "\(key): \(pace.count) x \(pace.ms / max(pace.count, 1)) ms, \(pace.lines) lines, \(pace.marks) covered" + (pace.failure.map { ", failed \($0)" } ?? "")
        }
    }
}

/// One frame of the screen, as pixels that can be looked at.
struct Picture {
    static let border = 0xE4707A  // of the window, so that the app can see where the window is: iOS does not tell

    let context: CGContext
    var width: Int { context.width }
    var height: Int { context.height }
    var image: CGImage? { context.makeImage() }

    init?(_ buffer: CVPixelBuffer) {
        var image: CGImage?
        VTCreateCGImageFromCVPixelBuffer(buffer, options: nil, imageOut: &image)
        guard let image else { return nil }
        self.init(image, image.width, image.height)
    }

    init?(_ image: CGImage, _ width: Int, _ height: Int) {
        guard let context = CGContext.pixels(width, height) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        self.context = context
    }

    private var bytes: UnsafePointer<UInt8> { UnsafePointer(context.data!.assumingMemoryBound(to: UInt8.self)) }

    func crop(_ region: CGRect) -> CGImage? { region.isNull ? nil : image?.cropping(to: region) }

    /// 64 pixels wide: too few to read anything in it.
    func small(_ region: CGRect) -> Picture? {
        crop(region).flatMap { Picture($0, 64, max(Int(64 * region.height / region.width), 1)) }
    }

    func differs(from other: Picture) -> Bool {
        guard width == other.width, height == other.height else { return true }
        let a = bytes, b = other.bytes
        var count = 0
        for i in stride(from: 0, to: width * height * 4, by: 4)
        where (0..<3).reduce(0, { $0 + abs(Int(a[i + $1]) - Int(b[i + $1])) }) > 60 { count += 1 }
        return count > 5
    }

    /// The average colour of the middle of a region.
    func colour(of region: CGRect) -> Int {
        guard let one = crop(region.insetBy(dx: region.width / 4, dy: region.height / 4)).flatMap({ Picture($0, 1, 1) }) else { return -1 }
        return Int(one.bytes[2]) << 16 | Int(one.bytes[1]) << 8 | Int(one.bytes[0])
    }

    /// Where the window is, by its border: two long lines in its colour, one above the other.
    func window() -> CGRect? {
        let bytes = bytes, step = max(width / 400, 1)
        func isBorder(_ x: Int, _ y: Int) -> Bool {
            let i = y * context.bytesPerRow + x * 4
            return abs(Int(bytes[i + 2]) - Self.border >> 16) < 40 && abs(Int(bytes[i + 1]) - Self.border >> 8 & 255) < 40 && abs(Int(bytes[i]) - Self.border & 255) < 40
        }
        func line(_ y: Int) -> ClosedRange<Int>? {
            var best = 0...0, from = -1
            for x in stride(from: 0, to: width, by: step) {
                guard isBorder(x, y) else { from = -1; continue }
                if from < 0 { from = x }
                if x - from > best.count { best = from...x }
            }
            return best.count > width / 4 ? best : nil
        }
        var top = -1, bottom = -1, first = 0...0
        for y in stride(from: 0, to: height, by: 2) {
            guard let line = line(y) else { continue }
            if top < 0 { (top, first) = (y, line) } else if abs(line.lowerBound - first.lowerBound) < width / 20, abs(line.upperBound - first.upperBound) < width / 20 { bottom = y }
        }
        guard top >= 0, bottom - top > height / 30 else { return nil }
        // The corners are round, so the sides are a little outside of the lines.
        let middle = (top + bottom) / 2, reach = width / 8
        let sides = (max(first.lowerBound - reach, 0)..<min(first.upperBound + reach, width)).filter { isBorder($0, middle) }
        guard let left = sides.first, let right = sides.last, right - left >= first.count - 1 else { return nil }
        return CGRect(x: left, y: top, width: right - left + 1, height: min(bottom + 2, height) - top)
    }

    /// The part above or below the window that has more room, in the window's shape. For now without the bars at the ends of the screen.
    func beside(_ window: CGRect) -> CGRect {
        let bar = CGFloat(height) / 10, above = (bar, window.minY), below = (window.maxY, CGFloat(height) - bar)
        let room = above.1 - above.0 > below.1 - below.0 ? above : below
        let tall = min(room.1 - room.0, CGFloat(width) * window.height / window.width)
        return tall < bar / 2 ? .null : CGRect(x: 0, y: room.1 - tall, width: CGFloat(width), height: tall).integral
    }
}
