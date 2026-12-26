import CoreGraphics
import CoreML
import JavaScriptCore
import Vision

/// Finds the words to cover in a picture of the screen. The lists and the rules are those of the extension: words.js is ios/satr.js.
final class Reader {
    struct Result {
        var marks: [CGRect] = []  // in pixels, from the top left
        var lines = 0
    }

    private let find: JSValue

    init?(words: URL?) {
        guard let words, let code = try? String(contentsOf: words, encoding: .utf8), let context = JSContext() else { return nil }
        context.evaluateScript(code)
        guard let find = context.objectForKeyedSubscript("find"), find.isObject else { return nil }
        self.find = find
    }

    /// processorOnly: without the graphics chip and the neural engine, which iOS may refuse to an app that is not in front.
    func read(_ image: CGImage, processorOnly: Bool) throws -> Result {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["ar-SA", "en-US"]  // with English first it reads no Arabic at all
        request.usesLanguageCorrection = false  // it would make other words of these
        if processorOnly {
            for (stage, devices) in try request.supportedComputeStageDevices {
                if let device = devices.first(where: { if case .cpu = $0 { true } else { false } }) { request.setComputeDevice(device, for: stage) }
            }
        }
        try VNImageRequestHandler(cgImage: image).perform([request])

        var result = Result()
        let size = CGSize(width: image.width, height: image.height)
        for line in request.results ?? [] {
            guard let text = line.topCandidates(1).first else { continue }
            result.lines += 1
            for pair in find.call(withArguments: [text.string])?.toArray() as? [[Int]] ?? [] {
                guard let range = Range(NSRange(location: pair[0], length: pair[1] - pair[0]), in: text.string),
                      let box = try? text.boundingBox(for: range)?.boundingBox else { continue }
                let mark = CGRect(x: box.minX * size.width, y: (1 - box.maxY) * size.height, width: box.width * size.width, height: box.height * size.height)
                result.marks.append(mark.insetBy(dx: -mark.height * 0.15, dy: -mark.height * 0.15))  // the box often cuts the first letter, or the tips
            }
        }
        return result
    }

    /// The same picture with a carpet over every word that was found.
    static func cover(_ image: CGImage, _ marks: [CGRect]) -> CGImage? {
        guard !marks.isEmpty else { return image }
        guard let context = CGContext.pixels(image.width, image.height) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        context.translateBy(x: 0, y: CGFloat(image.height))
        context.scaleBy(x: 1, y: -1)
        for mark in marks {
            let edge = max(mark.height * 0.09, 1), inside = mark.insetBy(dx: edge, dy: edge)
            context.saveGState()
            context.addPath(CGPath(roundedRect: mark, cornerWidth: min(edge * 1.5, mark.width / 2), cornerHeight: min(edge * 1.5, mark.height / 2), transform: nil))
            context.clip()
            context.setFillColor(.hex(0x7D2230))
            context.fill(mark)
            for x in stride(from: inside.minX + edge * 1.5, to: inside.maxX, by: edge * 7) {
                context.setFillColor(.hex(0x26365E))
                context.fill(CGRect(x: x, y: inside.minY, width: edge * 3, height: inside.height).intersection(inside))
                context.setFillColor(.hex(0xC9A24A))
                context.fill(CGRect(x: x + edge * 3, y: inside.minY, width: edge, height: inside.height).intersection(inside))
            }
            context.restoreGState()
        }
        return context.makeImage()
    }
}

extension CGColor {
    static func hex(_ hex: Int) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

extension CGContext {
    /// Four bytes for each pixel: blue, green, red and one that is not used.
    static func pixels(_ width: Int, _ height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    }
}
