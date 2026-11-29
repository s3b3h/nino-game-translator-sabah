// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Sorun Bildir'e eklenen fotoğraf: küçültülmüş JPEG. Mac'teki `PhotoAttachment` ile aynı sınırlar ve aynı sunucu biçimi
/// (`images`: en çok 3 × {mime, data}).
struct ReportPhoto: Identifiable, Equatable, Sendable {
    let id = UUID()
    let jpeg: Data

    /// Bildirim başına en çok (sunucu `images` için 3 kabul eder).
    static let maxCount = 3
    /// Bu boydan büyük veri okunmaz (yanlışlıkla seçilen video gibi).
    static let maxSourceBytes = 60 * 1024 * 1024
    /// En uzun kenar.
    static let maxSide = 1600
    /// Bunu geçerse boyut dörtte üçe indirilip yeniden denenir.
    static let targetBytes = 900 * 1024
    static let minSide = 200
    /// Resim başına (sıkıştırılmış) en çok.
    static let maxBytes = 1_000_000
    /// Bütün fotoğrafların toplamı; base64 4/3 büyütür, gövdenin 4 MB sınırına günlükle birlikte sığsın diye.
    static let maxTotalBytes = 2_800_000
    static let qualities: [Double] = [0.7, 0.55, 0.4]

    enum Failure: Error, Equatable { case unreadable, limit }

    /// Sunucuya giden biçim.
    var json: [String: Any] { ["mime": "image/jpeg", "data": jpeg.base64EncodedString()] }

    /// Resim verisinden (fotoğraf arşivi): döndürme uygulanmış, en çok 1600 piksel, ~900 KB JPEG.
    static func prepare(data: Data) throws -> ReportPhoto {
        guard data.count <= maxSourceBytes else { throw Failure.limit }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0,
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            throw Failure.unreadable
        }
        let width = (props[kCGImagePropertyPixelWidth] as? Int) ?? 0
        let height = (props[kCGImagePropertyPixelHeight] as? Int) ?? 0
        guard width > 0, height > 0 else { throw Failure.unreadable }
        var side = min(maxSide, max(width, height))
        while true {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: side,
            ]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
                  let flat = flatten(image) else { throw Failure.unreadable }
            for quality in qualities {
                if let jpeg = encode(flat, quality: quality), jpeg.count <= targetBytes || side <= minSide {
                    return try checked(jpeg)
                }
            }
            let next = side * 3 / 4
            if next < minSide {
                guard let jpeg = encode(flat, quality: qualities.last ?? 0.4) else { throw Failure.unreadable }
                return try checked(jpeg)
            }
            side = next
        }
    }

    private static func checked(_ jpeg: Data) throws -> ReportPhoto {
        guard jpeg.count <= maxBytes else { throw Failure.limit }
        return ReportPhoto(jpeg: jpeg)
    }

    /// Saydam alan beyaza boyanır.
    static func flatten(_ image: CGImage) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(rect)
        context.draw(image, in: rect)
        return context.makeImage()
    }

    static func encode(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }

    /// `existing`e `new`den sığanlar eklenir; sığmayan varsa `limited` doğru.
    static func merge(_ existing: [ReportPhoto], _ new: [ReportPhoto]) -> (photos: [ReportPhoto], limited: Bool) {
        var out = existing
        var limited = false
        for item in new {
            let total = out.reduce(0) { $0 + $1.jpeg.count }
            if out.count >= maxCount || total + item.jpeg.count > maxTotalBytes {
                limited = true
                continue
            }
            out.append(item)
        }
        return (out, limited)
    }
}

/// Bildirimin `log` alanı: Mac'teki gibi başta "Nino <sürüm>, iOS <sürüm>", sonra günlüklerin son kısmı.
enum ReportLog {
    /// Sunucu `log`un ilk 60 000 UTF-16 birimini tutar; en yeni satırlar kalsın diye sonundan bu kadarı gönderilir.
    static let maxUnits = 60_000
    /// Sunucunun bütün gövde sınırı.
    static let maxBodyBytes = 4 * 1024 * 1024

    static func collect(tvInstallLog: URL, appVersion: String, lines: Int = 200,
                        session: [String] = SessionLog.shared.snapshot()) -> String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let system = "iOS \(v.majorVersion).\(v.minorVersion)" + (v.patchVersion > 0 ? ".\(v.patchVersion)" : "")
        var parts = ["Nino \(appVersion), \(system)", "", "— tvinstall.log —"]
        if let data = try? Data(contentsOf: tvInstallLog), !data.isEmpty {
            let all = String(decoding: data, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: false)
            parts.append(all.suffix(lines).joined(separator: "\n"))
        } else {
            parts.append("(yok)")
        }
        // Oturum günlüğü sonda: sunucu baştan keser, biz sondan; en yeni satırlar kalır.
        parts += ["", "— session.log —", session.isEmpty ? "(yok)" : session.joined(separator: "\n")]
        return tail(parts.joined(separator: "\n"), limit: maxUnits)
    }

    /// Metnin sonundan en çok `limit` UTF-16 birimi; karakterin ortasından kesmez.
    static func tail(_ text: String, limit: Int) -> String {
        guard text.utf16.count > limit else { return text }
        var units = 0
        var start = text.endIndex
        for index in text.indices.reversed() {
            let n = String(text[index]).utf16.count
            if units + n > limit { break }
            units += n
            start = index
        }
        return String(text[start...])
    }
}
