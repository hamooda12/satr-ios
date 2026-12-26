import Foundation
import Vision
import ImageIO

// Reads every picture with Apple's own text recognition and prints each word with its place, as the iPhone app would.
let folder = CommandLine.arguments[1]
let request0 = VNRecognizeTextRequest()
request0.recognitionLevel = .accurate
print("LANGUAGES accurate:", (try? request0.supportedRecognitionLanguages())?.filter { $0.hasPrefix("ar") || $0.hasPrefix("en") } ?? [])
request0.recognitionLevel = .fast
print("LANGUAGES fast:", (try? request0.supportedRecognitionLanguages()) ?? [])
var result: [String: Any] = [:]
for file in try FileManager.default.contentsOfDirectory(atPath: folder).filter({ $0.hasSuffix(".png") }).sorted() {
    let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: folder + "/" + file) as CFURL, nil)!
    for side in [2778, 1852, 1389] {
        let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: side] as CFDictionary)!
        for languages in [["ar-SA", "en-US"], ["en-US", "ar-SA"]] {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = languages
            request.usesLanguageCorrection = false
            let start = Date()
            try VNImageRequestHandler(cgImage: image).perform([request])
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            var lines: [[String: Any]] = []
            for seen in request.results ?? [] {
                guard let best = seen.topCandidates(1).first else { continue }
                let text = best.string
                var words: [[String: Any]] = []
                text.enumerateSubstrings(in: text.startIndex..., options: .byWords) { word, range, _, _ in
                    guard let word, let box = try? best.boundingBox(for: range)?.boundingBox else { return }
                    words.append(["word": word, "from": text.utf16.distance(from: text.startIndex, to: range.lowerBound), "x": box.minX, "y": 1 - box.maxY, "w": box.width, "h": box.height])
                }
                lines.append(["text": text, "words": words])
            }
            result["\(file.dropLast(4)) \(side) \(languages[0].prefix(2))"] = ["ms": ms, "lines": lines]
        }
    }
}
try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted]).write(to: URL(fileURLWithPath: "read.json"))
