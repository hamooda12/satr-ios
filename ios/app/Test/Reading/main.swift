// Tries the reading and the covering on a Mac, with a drawn chat in place of the screen of the iPhone:
// swiftc -O ios/app/App/Reader.swift ios/app/App/Follower.swift ios/app/Test/Reading/main.swift -o reading && ./reading dist/app/words.js
import AppKit
import UniformTypeIdentifiers

setvbuf(stdout, nil, _IONBF, 0)
let size = CGSize(width: 1284, height: 2778)
let chat: [(text: String, word: String?)] = [
    ("كيفك يا زلمة شو الأخبار", nil), ("الحمد لله تمام، وينك اليوم؟", nil), ("كس امك على هالحكي", "كس"), ("كنت نايم والله", nil),
    ("يا ابن الشرموطة خلص", "الشرموطة"), ("what the fuck bro", "fuck"), ("بحكي معك بكرا إن شاء الله", nil), ("منيوك هالشب مش طبيعي", "منيوك"),
    ("طيب خلينا نطلع نتعشى", nil), ("بلا خرا هسا تعال", "خرا"), ("ok see you at the class", nil), ("this is bullshit", "bullshit"), ("تصبح على خير", nil)]
var places: [(word: String, box: CGRect)] = []

/// The chat as WhatsApp shows it at the usual text size, with the window over it.
func screen(scroll: CGFloat, window: CGRect?) -> CVPixelBuffer {
    var buffer: CVPixelBuffer?
    CVPixelBufferCreate(nil, Int(size.width), Int(size.height), kCVPixelFormatType_32BGRA,
                        [kCVPixelBufferIOSurfacePropertiesKey: [:], kCVPixelBufferCGImageCompatibilityKey: true] as CFDictionary, &buffer)
    CVPixelBufferLockBaseAddress(buffer!, [])
    let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer!), width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer!), space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
    context.setFillColor(.hex(0x0B141A))
    context.fill(CGRect(origin: .zero, size: size))
    places = []
    for (n, line) in chat.enumerated() {
        let text = NSMutableAttributedString(string: line.text, attributes: [.font: NSFont.systemFont(ofSize: 51), .foregroundColor: NSColor(white: 0.93, alpha: 1)])
        let drawn = CTLineCreateWithAttributedString(text), wide = CTLineGetTypographicBounds(drawn, nil, nil, nil)
        let middle = 420 + CGFloat(n) * 156 - scroll, left = n % 2 == 0 ? 60 : size.width - 60 - wide - 60
        context.setFillColor(.hex(n % 2 == 0 ? 0x202C33 : 0x005C4B))
        context.addPath(CGPath(roundedRect: CGRect(x: left - 30, y: size.height - middle - 60, width: wide + 60, height: 120), cornerWidth: 36, cornerHeight: 36, transform: nil))
        context.fillPath()
        context.textPosition = CGPoint(x: left, y: size.height - middle - 16)
        CTLineDraw(drawn, context)
        if let word = line.word {
            let range = (line.text as NSString).range(of: word)
            let ends = [range.location, range.location + range.length].map { CTLineGetOffsetForStringIndex(drawn, $0, nil) }.sorted()
            let ink = CTLineGetBoundsWithOptions(CTLineCreateWithAttributedString(text.attributedSubstring(from: range)), .useGlyphPathBounds)
            places.append((word, CGRect(x: left + ends[0], y: middle + 16 - ink.maxY, width: ends[1] - ends[0], height: ink.height)))
        }
    }
    if let window {
        context.setFillColor(.hex(0x1C1C1E))
        context.fill(CGRect(x: window.minX, y: size.height - window.maxY, width: window.width, height: window.height))
        context.setStrokeColor(.hex(Picture.border))
        context.setLineWidth(9)
        context.addPath(CGPath(roundedRect: CGRect(x: window.minX, y: size.height - window.maxY, width: window.width, height: window.height).insetBy(dx: 4.5, dy: 4.5),
                               cornerWidth: 40, cornerHeight: 40, transform: nil))
        context.strokePath()
    }
    CVPixelBufferUnlockBaseAddress(buffer!, [])
    return buffer!
}

var failures = 0
func check(_ good: Bool, _ what: String) {
    print(good ? "ok  " : "BAD ", what)
    if !good { failures += 1 }
}

func save(_ image: CGImage, _ name: String) {
    let file = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "\(name).png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(file, image, nil)
    CGImageDestinationFinalize(file)
}

/// Each bad word in the region has to look different from the screen, and the lines without one the same.
func judge(_ image: CGImage, _ region: CGRect, _ name: String) {
    save(image, name)
    guard let original = Picture(screen(scroll: scroll, window: nil))?.crop(region), let before = Picture(original, original.width, original.height),
          let after = Picture(image, image.width, image.height) else { return check(false, "\(name): no picture") }
    func isChanged(_ x: CGFloat, _ y: CGFloat) -> Bool {
        let place = CGRect(x: x - region.minX - 2, y: y - region.minY - 2, width: 4, height: 4)
        let (a, b) = (before.colour(of: place), after.colour(of: place))
        return [16, 8, 0].contains { abs((a >> $0 & 255) - (b >> $0 & 255)) > 12 }
    }
    let expected = places.filter { region.insetBy(dx: 0, dy: 20).contains($0.box) }
    for (word, box) in expected {
        var hits = 0
        for row in [0.05, 0.3, 0.5, 0.7, 0.95] { hits += (1..<20).filter { isChanged(box.minX + box.width * CGFloat($0) / 20, box.minY + box.height * row) }.count }
        check(hits >= 90, "\(name): \(word) is covered, \(hits) of 95 places")
    }
    var others = 0
    for (n, line) in chat.enumerated() where line.word == nil {
        let y = 420 + CGFloat(n) * 156 - scroll
        if region.minY + 40 < y, y < region.maxY - 40 { others += stride(from: region.minX + 20, to: region.maxX - 20, by: 6).filter { isChanged($0, y) }.count }
    }
    check(others == 0, "\(name): nothing else is covered")
    print("     \(expected.count) words were in it")
}

var scroll: CGFloat = 0
guard let reader = Reader(words: URL(fileURLWithPath: CommandLine.arguments[1])) else { fatalError("no words") }
let window = CGRect(x: 30, y: 640, width: 1224, height: 918)
var shown: [CGImage] = []

for (name, place) in [("under", Follower.Place.under), ("beside", .beside)] {
    var feed: (CVPixelBuffer) -> Void = { _ in }, folds = 0, moves = false
    let follower = Follower(reader: reader, fold: { flat in
        if flat { folds += 1 } else if moves { scroll += 140 }
        feed(screen(scroll: scroll, window: flat ? nil : window))
    }) { shown.append($0) }
    feed = follower.feed
    follower.place = place
    shown = []; scroll = 0
    follower.feed(screen(scroll: scroll, window: window))
    let found = Picture(screen(scroll: 0, window: window))!.window()
    check(found.map { abs($0.minX - window.minX) <= 6 && abs($0.minY - window.minY) <= 6 && abs($0.maxX - window.maxX) <= 6 && abs($0.maxY - window.maxY) <= 6 } == true, "\(name): the window is found at \(found ?? .null)")
    let region = place == .under ? found! : Picture(screen(scroll: 0, window: window))!.beside(found!)
    follower.step(at: 0)
    check(shown.allSatisfy { $0.width == 20 }, "\(name): blurred first")
    follower.step(at: 0.1)
    check(shown.allSatisfy { $0.width == 20 } && folds == 0, "\(name): waits until the screen is still")
    follower.step(at: 0.4)
    check(shown.last?.width == Int(region.width) && folds == (place == .under ? 1 : 0), "\(name): then shown")
    judge(shown.last!, region, "\(name)-1")
    follower.feed(screen(scroll: 0, window: window))
    var before = shown.count
    follower.step(at: 0.8)
    follower.step(at: 1.2)
    check(shown.count == before && folds < 2, "\(name): the same screen is not read again")

    scroll = 420
    follower.feed(screen(scroll: scroll, window: window))
    follower.step(at: 1.3)
    check(shown.count == before + 1 && shown.last!.width == 20, "\(name): blurred when it moves")
    follower.step(at: 1.7)
    judge(shown.last!, region, "\(name)-2")

    // It moves on while it is being read: what was read may not be shown any more.
    scroll = 560
    follower.feed(screen(scroll: scroll, window: window))
    follower.step(at: 1.8)
    let later = screen(scroll: 700, window: window)
    DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) { follower.feed(later) }
    before = shown.count
    follower.step(at: 2.2)
    check(shown.count > before && shown[before...].allSatisfy { $0.width == 20 }, "\(name): a screen that moved on is blurred, not shown")

    if place == .under {
        // It goes on moving while the window looks under itself: that picture is old already.
        moves = true; scroll = 0
        follower.feed(screen(scroll: scroll, window: window))
        follower.step(at: 1e9)
        before = shown.count
        follower.step(at: 1e9 + 0.4)
        check(shown.count == before, "\(name): what is old already is not read")
        folds = 0
        follower.step(at: 1e9 + 0.8)
        check(folds == 0, "\(name): then it waits before it folds again")
    } else {
        follower.feed(screen(scroll: 0, window: nil))
        before = shown.count
        follower.step(at: 1.25)
        check(shown.count == before, "\(name): no window, nothing to do")
    }
    for line in follower.report { print("    ", line) }
}

print(failures == 0 ? "RESULT all good" : "RESULT \(failures) bad")
exit(failures == 0 ? 0 : 1)
