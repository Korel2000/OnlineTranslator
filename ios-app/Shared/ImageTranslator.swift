// Copyright (c) 2026 Omri Guez. All rights reserved.
import UIKit

struct ImageTranslation {
    let original: UIImage
    let translated: UIImage
    let blockCount: Int
}

enum ImageTranslator {
    /// Redraws the picture upright (EXIF) and scales huge photos down, so recognition stays fast and memory stays low.
    static func normalized(_ image: UIImage, maxSide: CGFloat = 2600) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        let scale = longest > maxSide ? maxSide / longest : 1
        let size = CGSize(width: floor(image.size.width * scale), height: floor(image.size.height * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    static func translate(_ source: UIImage, to language: Language, from sourceLanguage: String? = nil, maxSide: CGFloat = 2600,
                          status: @escaping (String) -> Void) async throws -> ImageTranslation {
        let base = normalized(source, maxSide: maxSide)
        status(NSLocalizedString("Reading the text…", comment: ""))
        let blocks = try await OCRService.recognize(base)
        if blocks.isEmpty { return ImageTranslation(original: base, translated: base, blockCount: 0) }

        status(NSLocalizedString("Translating…", comment: ""))
        let translations = try await TranslationEngine.shared.translate(blocks.map { $0.text }, to: language.code, from: sourceLanguage)

        status(NSLocalizedString("Drawing the result…", comment: ""))
        let result = render(base: base, blocks: blocks, translations: translations, rtl: language.isRTL)
        return ImageTranslation(original: base, translated: result, blockCount: blocks.count)
    }

    // MARK: Drawing

    static func render(base: UIImage, blocks: [TextBlock], translations: [String], rtl: Bool) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let cg = base.cgImage
        return UIGraphicsImageRenderer(size: base.size, format: format).image { _ in
            base.draw(at: .zero)
            for (i, block) in blocks.enumerated() where i < translations.count {
                let translated = translations[i].trimmingCharacters(in: .whitespacesAndNewlines)
                if translated.isEmpty || translated.caseInsensitiveCompare(block.text) == .orderedSame { continue }

                let pad = max(2, block.lineHeight * 0.12)
                let rect = block.rect.insetBy(dx: -pad, dy: -pad * 0.6)
                let background = cg.flatMap { backgroundColor(around: block.rect, in: $0) } ?? UIColor.white
                background.setFill()
                UIBezierPath(roundedRect: rect, cornerRadius: min(6, block.lineHeight * 0.25)).fill()

                drawFitted(translated, in: rect.insetBy(dx: pad * 0.5, dy: pad * 0.3),
                           lineHeight: block.lineHeight, color: readableColor(on: background), rtl: rtl)
            }
        }
    }

    private static func drawFitted(_ text: String, in rect: CGRect, lineHeight: CGFloat, color: UIColor, rtl: Bool) {
        let style = NSMutableParagraphStyle()
        style.alignment = rtl ? .right : .left
        style.baseWritingDirection = rtl ? .rightToLeft : .leftToRight
        style.lineBreakMode = .byWordWrapping

        func attributes(_ size: CGFloat) -> [NSAttributedString.Key: Any] {
            return [.font: UIFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: color, .paragraphStyle: style]
        }

        var low: CGFloat = 6
        var high = max(8, min(lineHeight * 1.05, 64))
        for _ in 0 ..< 9 {
            let mid = (low + high) / 2
            let needed = (text as NSString).boundingRect(with: CGSize(width: rect.width, height: .greatestFiniteMagnitude),
                                                          options: [.usesLineFragmentOrigin, .usesFontLeading],
                                                          attributes: attributes(mid), context: nil).height
            if needed <= rect.height { low = mid } else { high = mid }
        }
        let attrs = attributes(low)
        let height = (text as NSString).boundingRect(with: CGSize(width: rect.width, height: .greatestFiniteMagnitude),
                                                      options: [.usesLineFragmentOrigin, .usesFontLeading],
                                                      attributes: attrs, context: nil).height
        let drawRect = CGRect(x: rect.minX, y: rect.minY + max(0, (rect.height - height) / 2), width: rect.width, height: min(height, rect.height))
        (text as NSString).draw(with: drawRect, options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attrs, context: nil)
    }

    // MARK: Colours

    /// The colour around a block of text: the average of four thin strips just outside it.
    private static func backgroundColor(around rect: CGRect, in image: CGImage) -> UIColor? {
        let t: CGFloat = 3
        let strips = [
            CGRect(x: rect.minX, y: rect.minY - t, width: rect.width, height: t),
            CGRect(x: rect.minX, y: rect.maxY, width: rect.width, height: t),
            CGRect(x: rect.minX - t, y: rect.minY, width: t, height: rect.height),
            CGRect(x: rect.maxX, y: rect.minY, width: t, height: rect.height)
        ]
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        var n: CGFloat = 0
        for strip in strips {
            if let c = averageColor(of: strip, in: image) { r += c.0; g += c.1; b += c.2; n += 1 }
        }
        if n == 0 { return nil }
        return UIColor(red: r / n, green: g / n, blue: b / n, alpha: 1)
    }

    private static func averageColor(of rect: CGRect, in image: CGImage) -> (CGFloat, CGFloat, CGFloat)? {
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let clipped = rect.integral.intersection(bounds)
        if clipped.isNull || clipped.width < 1 || clipped.height < 1 { return nil }
        guard let crop = image.cropping(to: clipped) else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        let drawn: Bool = pixel.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        if !drawn { return nil }
        return (CGFloat(pixel[0]) / 255, CGFloat(pixel[1]) / 255, CGFloat(pixel[2]) / 255)
    }

    private static func readableColor(on background: UIColor) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        background.getRed(&r, green: &g, blue: &b, alpha: &a)
        let luminance = 0.299 * r + 0.587 * g + 0.114 * b
        return luminance > 0.55 ? UIColor(white: 0.08, alpha: 1) : UIColor.white
    }
}
