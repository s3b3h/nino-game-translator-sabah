// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import CoreGraphics
import Foundation
import UniformTypeIdentifiers

// Temiz bileşik kare (çizgisiz ekran resmi): PS5 karesi + TV'nin çizdiği katman; üst şerit ve okuma kutuları yok.
// `frames/` klasöründe: `r-<zaman>.jpg` ham PS5 karesi (2 sn'de bir), `c-<zaman>.jpg` temiz bileşik (küçük, hızlı
// bakmak için), `o-<zaman>.png` TV katmanı (1920×1080, saydam; yalnız katman DEĞİŞİNCE yazılır, o andan sonraki
// kareler için geçerlidir). `nino-debug kare` ham kare + o andaki katmandan tam çözünürlükte yeniden kurar.

public enum DebugCleanFrame {
    /// Tam çözünürlük (TV sayfası ve PS5 Remote Play 1080p).
    public static let width = 1920
    public static let height = 1080
    public static let rawPrefix = "r-"
    public static let cleanPrefix = "c-"
    public static let overlayPrefix = "o-"

    /// PS5 karesi + katman, `size` tuvalinde (verilmezse karenin kendi boyu). Kare en-boy korunarak sığdırılır, katman
    /// bütün tuvali kaplar (TV'de PS5 görüntüsü tam ekrandır). Katman yoksa yalnız kare.
    public static func compose(_ image: CGImage, overlay: CGImage?, size: (width: Int, height: Int)? = nil) -> CGImage? {
        let w = size?.width ?? image.width, h = size?.height ?? image.height
        if overlay == nil, w == image.width, h == image.height { return image }
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let canvas = CGRect(x: 0, y: 0, width: w, height: h)
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        ctx.fill(canvas)
        ctx.interpolationQuality = .high
        ctx.draw(image, in: DebugVideoSegment.fit(CGSize(width: image.width, height: image.height), in: canvas.size))
        if let overlay { ctx.draw(overlay, in: canvas) }
        return ctx.makeImage()
    }

    /// Katmanı 1920×1080 saydam tuvale çizer (`o-` dosyası ve değişiklik denetimi için tek biçim). nil: boş katman.
    public static func normalizedOverlay(_ overlay: CGImage?) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        if let overlay {
            ctx.interpolationQuality = .high
            ctx.draw(overlay, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return ctx.makeImage()
    }

    /// Katmanın piksel özeti (aynı katman yeniden yazılmasın).
    public static func fingerprint(_ image: CGImage?) -> Int {
        guard let image, let data = image.dataProvider?.data else { return 0 }
        var h = Hasher()
        h.combine(image.width)
        h.combine(image.height)
        let n = CFDataGetLength(data)
        if let p = CFDataGetBytePtr(data) { h.combine(bytes: UnsafeRawBufferPointer(start: p, count: n)) }
        return h.finalize()
    }

    // MARK: Dosya adları

    /// `DebugFrameRules.stamp` biçimi: ISO 8601 UTC, `:` yerine `-` (`2026-11-22T22-08-57.526Z`).
    public static func stamp(_ date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: date).replacingOccurrences(of: ":", with: "-")
    }

    /// `r-…jpg`, `c-…jpg`, `o-…png` adındaki zaman.
    public static func date(fromName name: String) -> Date? {
        guard name.count > 2, let dot = name.lastIndex(of: ".") else { return nil }
        let body = String(name[name.index(name.startIndex, offsetBy: 2)..<dot])
        guard let t = body.firstIndex(of: "T") else { return nil }
        let time = body[body.index(after: t)...].replacingOccurrences(of: "-", with: ":")
        let iso = String(body[..<t]) + "T" + time
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: iso) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: iso)
    }

    /// Klasördeki bir türün dosyaları, zamana göre sıralı.
    public static func list(_ folder: URL, prefix: String, ext: String) -> [(url: URL, date: Date)] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { $0.hasPrefix(prefix) && $0.hasSuffix("." + ext) }
            .compactMap { n in date(fromName: n).map { (folder.appendingPathComponent(n), $0) } }
            .sorted { $0.date < $1.date }
    }

    /// Silinecek katman dosyaları: en eski ham kareden (ya da video parçasından, `since`) önceki katmanlardan yalnız
    /// sonuncusu kalır (o anki katman odur); en çok `cap` dosya.
    public static func overlaysToDelete(_ names: [String], since: Date?, cap: Int = 600) -> [String] {
        let mine = names.filter { $0.hasPrefix(overlayPrefix) && $0.hasSuffix(".png") }
            .compactMap { n in date(fromName: n).map { (n, $0) } }.sorted { $0.1 < $1.1 }
        var gone = Set<String>()
        if let since {
            let older = mine.filter { $0.1 <= since }
            for o in older.dropLast() { gone.insert(o.0) }
        }
        let left = mine.filter { !gone.contains($0.0) }
        if left.count > cap { for o in left.prefix(left.count - cap) { gone.insert(o.0) } }
        return mine.map(\.0).filter { gone.contains($0) }
    }

    // MARK: kare

    public enum StillError: Error, CustomStringConvertible {
        case noFrames(URL)
        case outOfRange(wanted: Date, first: Date, last: Date)
        case unreadable(URL)
        public var description: String {
            switch self {
            case let .noFrames(u):
                return "Ham kare yok: \(u.path)\nKareler yalnız admin modunda (ninoAdminMode) ya da Debug yapısında, PS5 görüntüsü gelirken yazılır."
            case let .outOfRange(w, f, l):
                let fmt = DateFormatter()
                fmt.dateFormat = "HH:mm:ss"
                return "\(fmt.string(from: w)) için temiz ham kare yok. Ham kareler \(fmt.string(from: f))–\(fmt.string(from: l)) arasını kapsıyor "
                    + "(son ~4 dk, 2 sn'de bir). Daha eskisi için yalnız çizimli düşük çözünürlüklü kayıt var (debug-kayit/ps5, 960×540); "
                    + "çizgisiz tam çözünürlük için o sırada frames/video/KAYIT açık olmalı."
            case let .unreadable(u): return "Okunamadı: \(u.path)"
            }
        }
    }

    public struct Still {
        public var image: CGImage
        /// Kullanılan ham karenin zamanı ve kaynağı.
        public var frameDate: Date
        public var source: URL
        public var sourceSize: (width: Int, height: Int)
        /// Kullanılan katman (nil: katman kaydı yok, yalnız PS5 karesi).
        public var overlay: URL?
        /// Katman o an için kesin mi (o andan önce ve sonra kayıt var). false ise `overlay` nil.
        public var overlayKnown: Bool
    }

    /// İstenen ana (nil: en yeni) en yakın ham kare + o anki katman, 1920×1080. Ham kare `maxGap` sn'den uzaksa
    /// `frames/video/` parçalarına (KAYIT açıkken, 1920×1080 ham) bakılır; o da yoksa hata.
    public static func still(frames: URL, at wanted: Date?, maxGap: TimeInterval = 3) throws -> Still {
        let raws = list(frames, prefix: rawPrefix, ext: "jpg")
        let overlays = list(frames, prefix: overlayPrefix, ext: "png")
        var picked: (image: CGImage, date: Date, url: URL)?
        if let wanted {
            if let near = raws.min(by: { abs($0.date.timeIntervalSince(wanted)) < abs($1.date.timeIntervalSince(wanted)) }),
               abs(near.date.timeIntervalSince(wanted)) <= maxGap {
                guard let img = DebugImageIO.read(near.url) else { throw StillError.unreadable(near.url) }
                picked = (img, near.date, near.url)
            } else if let v = videoFrame(frames.appendingPathComponent("video", isDirectory: true), at: wanted, maxGap: maxGap) {
                picked = v
            } else if let first = raws.first, let last = raws.last {
                throw StillError.outOfRange(wanted: wanted, first: first.date, last: last.date)
            } else {
                throw StillError.noFrames(frames)
            }
        } else {
            guard let last = raws.last else { throw StillError.noFrames(frames) }
            guard let img = DebugImageIO.read(last.url) else { throw StillError.unreadable(last.url) }
            picked = (img, last.date, last.url)
        }
        let p = picked!
        // O anki katman: zamanı karenin zamanına eşit ya da önce olan en yeni katman. En eski katmandan önceki bir an için
        // katman bilinmez (ilk katman kaydı ondan sonra başladı).
        let layer = overlays.last { $0.date <= p.date.addingTimeInterval(0.05) }
        let overlayImage = layer.flatMap { DebugImageIO.read($0.url) }
        guard let out = compose(p.image, overlay: overlayImage, size: (width, height)) else { throw StillError.unreadable(p.url) }
        return Still(image: out, frameDate: p.date, source: p.url, sourceSize: (p.image.width, p.image.height),
                     overlay: overlayImage == nil ? nil : layer?.url, overlayKnown: overlayImage != nil)
    }

    /// Kareyi yazar: `.png` (kayıpsız, varsayılan) ya da `.jpg` (kalite 0.95).
    @discardableResult
    public static func write(_ still: Still, to url: URL) -> Bool {
        let jpeg = ["jpg", "jpeg"].contains(url.pathExtension.lowercased())
        return DebugImageIO.write(still.image, to: url, type: jpeg ? .jpeg : .png, quality: jpeg ? 0.95 : nil)
    }

    /// `kare-<yerel saat>.png` adı.
    public static func outputName(_ date: Date, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.timeZone = timeZone
        f.dateFormat = "yyyy-MM-dd_HH-mm-ss.SSS"
        return "kare-\(f.string(from: date)).png"
    }

    /// `şimdi`/`simdi`/boş: nil (en yeni kare); `HH:MM:SS` ya da `HH:MM`: bugün o saat (ileri bir saatse dün).
    public static func parseMoment(_ args: [String], now: Date, calendar: Calendar = .current) -> Date?? {
        let text = args.joined(separator: " ").lowercased().trimmingCharacters(in: .whitespaces)
        if text.isEmpty || text == "şimdi" || text == "simdi" || text == "now" { return .some(nil) }
        guard let d = DebugRange.clock(text, on: now, calendar) else { return nil }
        return .some(d > now ? calendar.date(byAdding: .day, value: -1, to: d)! : d)
    }

    /// KAYIT parçalarından (`<başlangıç>-<bitiş>.mov` ya da açık `<başlangıç>.mov`) o ana en yakın kare.
    static func videoFrame(_ folder: URL, at wanted: Date, maxGap: TimeInterval) -> (image: CGImage, date: Date, url: URL)? {
        let ms = Int64(wanted.timeIntervalSince1970 * 1000)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in names where name.hasSuffix(".mov") {
            guard let p = DebugRecordLayout.parseName(name), p.start <= ms, ms <= (p.end ?? Int64.max) else { continue }
            let url = folder.appendingPathComponent(name)
            var best: (CGImage, Int64)?
            DebugExport.readFrames(url) { pts, image in
                let wall = p.start + pts
                if best == nil || abs(wall - ms) < abs(best!.1 - ms) { best = (image, wall) }
            }
            if let best, Double(abs(best.1 - ms)) <= maxGap * 1000 {
                return (best.0, Date(timeIntervalSince1970: TimeInterval(best.1) / 1000), url)
            }
        }
        return nil
    }
}
