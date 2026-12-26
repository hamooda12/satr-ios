import CoreML
import Foundation
import ImageIO
import Vision

// Reads every picture with Apple's own text recognition and writes each word with its place, as the iPhone app would.
setvbuf(stdout, nil, _IONBF, 0)
let folder = CommandLine.arguments[1]
let probe = VNRecognizeTextRequest()
print("LANGUAGES", (try? probe.supportedRecognitionLanguages())?.filter { $0.hasPrefix("ar") || $0.hasPrefix("en") } ?? ["none"], "revision", probe.revision)
print("DEVICES", (try? probe.supportedComputeStageDevices)?.map { "\($0.key.rawValue): \($0.value)" } ?? [])
var result: [String: Any] = [:]
var failures: [String: Int] = [:]

func read(_ image: CGImage, _ languages: [String], cpu: Bool) throws -> [VNRecognizedTextObservation] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = languages
    request.usesLanguageCorrection = false
    if cpu {
        for (stage, devices) in try request.supportedComputeStageDevices {
            if let device = devices.first(where: { if case .cpu = $0 { true } else { false } }) { request.setComputeDevice(device, for: stage) }
        }
    }
    try VNImageRequestHandler(cgImage: image).perform([request])
    return request.results ?? []
}

for file in try FileManager.default.contentsOfDirectory(atPath: folder).filter({ $0.hasSuffix(".png") }).sorted() {
    let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: folder + "/" + file) as CFURL, nil)!
    for side in [2778, 1852, 1389] {
        let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: side] as CFDictionary)!
        for languages in [["ar-SA", "en-US"], ["en-US", "ar-SA"]] {
            let start = Date()
            let seen: [VNRecognizedTextObservation]
            do { seen = try read(image, languages, cpu: true) } catch { failures["\(error)", default: 0] += 1; continue }
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            var lines: [[String: Any]] = []
            for one in seen {
                guard let best = one.topCandidates(1).first else { continue }
                let text = best.string
                var words: [[String: Any]] = []
                text.enumerateSubstrings(in: text.startIndex..., options: .byWords) { word, range, _, _ in
                    guard let word, let box = (try? best.boundingBox(for: range))?.boundingBox else { return }
                    words.append(["word": word, "from": text.utf16.distance(from: text.startIndex, to: range.lowerBound), "x": box.minX, "y": 1 - box.maxY, "w": box.width, "h": box.height])
                }
                lines.append(["text": text, "words": words])
            }
            result["\(file.dropLast(4)) \(side) \(languages[0].prefix(2))"] = ["ms": ms, "lines": lines]
        }
    }
}
print("READ", result.count, "FAILED", failures)
try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted]).write(to: URL(fileURLWithPath: "read.json"))
