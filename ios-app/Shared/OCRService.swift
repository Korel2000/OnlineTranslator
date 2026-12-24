// Copyright (c) 2026 Omri Guez. All rights reserved.
import UIKit
import Vision

/// A paragraph of text found in an image. `rect` is in image pixels, origin at the top left.
struct TextBlock {
    var text: String
    var rect: CGRect
    var lineHeight: CGFloat
    var lineCount: Int
}

enum OCRService {
    static func recognize(_ image: UIImage) async throws -> [TextBlock] {
        guard let cgImage = image.cgImage else { return [] }
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)

        let lines: [TextBlock] = try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                if #available(iOS 16.0, *) {
                    request.automaticallyDetectsLanguage = true
                } else if let supported = try? request.supportedRecognitionLanguages() {
                    request.recognitionLanguages = supported
                }
                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                do {
                    try handler.perform([request])
                    let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                    var found: [TextBlock] = []
                    for observation in observations {
                        guard let candidate = observation.topCandidates(1).first else { continue }
                        let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
                        if text.isEmpty || candidate.confidence < 0.3 { continue }
                        let box = observation.boundingBox
                        let rect = CGRect(x: box.minX * width,
                                          y: (1 - box.maxY) * height,
                                          width: box.width * width,
                                          height: box.height * height)
                        found.append(TextBlock(text: text, rect: rect, lineHeight: rect.height, lineCount: 1))
                    }
                    continuation.resume(returning: found)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
        return group(lines)
    }

    /// Joins neighbouring lines of the same paragraph, so a sentence is translated as a whole.
    static func group(_ lines: [TextBlock]) -> [TextBlock] {
        let sorted = lines.sorted { a, b in
            if abs(a.rect.minY - b.rect.minY) > min(a.lineHeight, b.lineHeight) * 0.5 { return a.rect.minY < b.rect.minY }
            return a.rect.minX < b.rect.minX
        }
        var blocks: [TextBlock] = []
        for line in sorted {
            var merged = false
            for i in stride(from: blocks.count - 1, through: max(0, blocks.count - 12), by: -1) {
                let block = blocks[i]
                if canContinue(block, with: line) {
                    var b = block
                    b.text += " " + line.text
                    b.rect = b.rect.union(line.rect)
                    b.lineHeight = (b.lineHeight * CGFloat(b.lineCount) + line.lineHeight) / CGFloat(b.lineCount + 1)
                    b.lineCount += 1
                    blocks[i] = b
                    merged = true
                    break
                }
            }
            if !merged { blocks.append(line) }
        }
        return blocks
    }

    private static func canContinue(_ block: TextBlock, with line: TextBlock) -> Bool {
        let h = block.lineHeight
        if block.lineCount >= 10 { return false }
        let ratio = line.lineHeight / max(h, 1)
        if ratio < 0.75 || ratio > 1.33 { return false }
        let gap = line.rect.minY - block.rect.maxY
        if gap < -h * 0.4 || gap > h * 0.7 { return false }
        let leftAligned = abs(line.rect.minX - block.rect.minX) < h * 1.2
        let centred = abs(line.rect.midX - block.rect.midX) < h * 1.5
        let rightAligned = abs(line.rect.maxX - block.rect.maxX) < h * 1.2
        if !(leftAligned || centred || rightAligned) { return false }
        // a line that ends a sentence and a line that starts a new capitalised item are rarely one paragraph
        if let last = block.text.last, ".!?:".contains(last), block.lineCount == 1, block.rect.width < line.rect.width * 0.5 { return false }
        return true
    }
}
