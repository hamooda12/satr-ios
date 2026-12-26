import CoreGraphics
import CoreVideo
import Foundation
import VideoToolbox

/// Follows the screen. When it changes, the window is blurred at once, and shows the text again with its words covered when it has been read,
/// so it never shows anything that was not read.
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
    private let fold: (Bool) -> Void, show: (CGImage) -> Void
    private let queue = DispatchQueue(label: "satr.follower", qos: .userInitiated)
    private let lock = NSLock()
    private var timer: DispatchSourceTimer?
    private var latest: CVPixelBuffer?
    private var picture: Picture?  // what is read: for `.under` the screen as it was without the window
    private var region = CGRect.null, cells: Picture?, since = 0.0, isRead = false
    private var looks = Pace(), blinks = 0

    init(reader: Reader, fold: @escaping (Bool) -> Void, show: @escaping (CGImage) -> Void) {
        self.reader = reader
        self.fold = fold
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
            if place == .beside { self.picture = picture }
            if changed(picture) { blur(at: now) }
        }
        guard !isRead, !region.isNull, now - since > (place == .under ? 0.3 : 0.15) else { return }
        if place == .under {
            guard let bare = look() else { since = now + 1; return }
            picture = bare
            if let blurred = bare.small(region, 20)?.image { show(blurred) }
        }
        guard let image = picture?.crop(region), let covered = read(image) else { since = now + 1; return }
        // The screen may have moved on while this was read.
        if let picture = next() {
            if place == .beside { self.picture = picture }
            if changed(picture) { return blur(at: Date.timeIntervalSinceReferenceDate) }
        }
        isRead = true
        show(covered)
    }

    /// Folds the window for a moment and takes the screen without it. Nil if the screen moved on meanwhile, or if the window did not fold.
    private func look() -> Picture? {
        let start = Date()
        func wait(_ seconds: Double, until done: () -> Bool) { let end = Date() + seconds; while !done(), Date() < end { usleep(8000) } }
        var bare: Picture?
        func isBare() -> Bool {
            if let picture = next(), picture.window() == nil { bare = picture }
            return bare != nil
        }
        fold(true)
        wait(0.7, until: isBare)
        if bare != nil { usleep(30000); _ = isBare() }  // the end of the folding
        fold(false)
        let ms = Int(Date().timeIntervalSince(start) * 1000)

        // iOS may open it in another size or place.
        region = .null
        cells = nil
        var still = Date()
        wait(1.5) {
            if let picture = next(), changed(picture) { still = Date() }
            return !region.isNull && Date().timeIntervalSince(still) > 0.15
        }
        let isSame = cells.flatMap { now in bare?.small(around: region).map { !now.differs(from: $0, by: 0.04) } } ?? false
        lock.withLock {
            looks.count += 1
            looks.ms += ms
            if !isSame { blinks += 1 }
        }
        return isSame ? bare : nil
    }

    /// Compares small versions, so that a blinking cursor does not count. What is under the window cannot be seen, so there everything around it is compared.
    private func changed(_ picture: Picture) -> Bool {
        guard let window = picture.window() else { return false }  // it is being moved, or something is in front of it
        let region = place == .under ? window : picture.beside(window)
        guard !region.isNull, let cells = place == .under ? picture.small(around: window) : picture.small(region) else { return false }
        if let old = self.cells, abs(region.minX - self.region.minX) < 4, abs(region.minY - self.region.minY) < 4,
           abs(region.height - self.region.height) < 4, !cells.differs(from: old) { return false }
        self.region = region
        self.cells = cells
        return true
    }

    private func blur(at now: Double) {
        since = now
        isRead = false
        if let blurred = picture?.small(region, 20)?.image { show(blurred) }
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
        let looked = lock.withLock { looks.count == 0 ? [] : ["looked under it: \(looks.count) x \(looks.ms / looks.count) ms, \(blinks) for nothing, window \(Int(region.width))x\(Int(region.height))"] }
        return looked + lock.withLock { log }.sorted { $0.key < $1.key }.map { key, pace in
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

    /// To compare 64 pixels are enough. To show it blurred there have to be fewer: with 64 one can still guess the words.
    func small(_ region: CGRect, _ wide: Int = 64) -> Picture? {
        crop(region).flatMap { Picture($0, wide, max(Int(CGFloat(wide) * region.height / region.width), 1)) }
    }

    /// The whole screen like that, without the window, its shadow and the bar at the top.
    func small(around window: CGRect) -> Picture? {
        guard let small = small(CGRect(x: 0, y: 0, width: width, height: height)) else { return nil }
        let scale = 64 / CGFloat(width), margin = CGFloat(width) / 10
        small.context.setFillColor(.hex(0))
        for hole in [window.insetBy(dx: -margin, dy: -margin), CGRect(x: 0, y: 0, width: width, height: height / 20)] {
            small.context.fill(CGRect(x: hole.minX * scale, y: CGFloat(small.height) - hole.maxY * scale, width: hole.width * scale, height: hole.height * scale))
        }
        return small
    }

    /// By more than a few pixels, or by more than a part of all of them.
    func differs(from other: Picture, by part: Double = 0) -> Bool {
        guard width == other.width, height == other.height else { return true }
        let a = bytes, b = other.bytes
        var count = 0
        for i in stride(from: 0, to: width * height * 4, by: 4)
        where (0..<3).reduce(0, { $0 + abs(Int(a[i + $1]) - Int(b[i + $1])) }) > 60 { count += 1 }
        return count > max(5, Int(part * Double(width * height)))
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
