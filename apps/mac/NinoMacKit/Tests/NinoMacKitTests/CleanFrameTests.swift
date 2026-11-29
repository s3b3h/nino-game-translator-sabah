// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import CoreGraphics
import Foundation
import NinoCore
import NinoDebugKit
import XCTest
@testable import NinoMacKit

/// Çizgisiz kare: `c-*.jpg` (şerit ve kesik çizgili kutu yok), `o-*.png` katmanı, `nino-debug kare` 1920×1080.
final class CleanFrameTests: XCTestCase {
    var root: URL!

    override func setUp() {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("nino-clean-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    static let gray: (UInt8, UInt8, UInt8) = (110, 110, 110)

    static func flat(width: Int = 1920, height: Int = 1080) -> CGImage {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(srgbRed: 110 / 255, green: 110 / 255, blue: 110 / 255, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()!
    }

    /// Saydam katman; ortada (kare oranında 0.45–0.55 × 0.45–0.55) opak kırmızı blok.
    static func redLayer(width: Int = 1280, height: Int = 720) -> CGImage {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: Double(width) * 0.45, y: Double(height) * 0.45, width: Double(width) * 0.1, height: Double(height) * 0.1))
        return ctx.makeImage()!
    }

    /// Resmin RGBA pikselleri (üstten aşağı satırlar).
    struct Pixels {
        let w: Int, h: Int
        var data: [UInt8]
        init(_ img: CGImage) {
            w = img.width
            h = img.height
            data = [UInt8](repeating: 0, count: w * h * 4)
            let ctx = CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        func at(_ x: Int, _ y: Int) -> (Int, Int, Int) {
            let i = (y * w + x) * 4
            return (Int(data[i]), Int(data[i + 1]), Int(data[i + 2]))
        }
        /// Gri zeminden en çok `tol` sapma mı.
        func isGray(_ x: Int, _ y: Int, tol: Int = 14) -> Bool {
            let p = at(x, y)
            return abs(p.0 - 110) <= tol && abs(p.1 - 110) <= tol && abs(p.2 - 110) <= tol
        }
    }

    /// Şeridin ve kutuların çizildiği yerler (üstten aşağı piksel): üst 90 satırlık şerit; okuma bölgesi, yazı kutusu ve
    /// köşe kutularının kenarları.
    static func linePoints(w: Int, h: Int, boxes: [GameReading.Box]) -> (strip: [(Int, Int)], edges: [(Int, Int)]) {
        var strip: [(Int, Int)] = []
        for y in stride(from: 2, to: 88, by: 6) { for x in stride(from: 4, to: w - 4, by: 23) { strip.append((x, y)) } }
        var edges: [(Int, Int)] = []
        for b in boxes {
            let l = Int(b.left * Double(w)), r = min(w - 1, Int(b.right * Double(w))), t = Int(b.top * Double(h)),
                bt = min(h - 1, Int(b.bottom * Double(h)))
            for y in stride(from: max(t, 100), to: bt, by: 1) {
                edges.append((l, y)); edges.append((min(w - 1, l + 1), y)); edges.append((max(0, r - 1), y)); edges.append((r, y))
            }
            for x in stride(from: l, to: r, by: 1) where bt > 100 {
                edges.append((x, bt)); edges.append((x, max(0, bt - 1)))
                if t > 100 { edges.append((x, t)); edges.append((x, t + 1)) }
            }
        }
        return (strip, edges)
    }

    func testCleanFrameHasNoStripAndNoDashedBoxes() throws {
        let area = GameReading.Box(left: 0.1, top: 0.6, right: 0.9, bottom: 0.97)
        let text = GameReading.Box(left: 0.3, top: 0.8, right: 0.7, bottom: 0.86)
        let rec = DebugFrameRecorder(folder: root) {
            DebugFrameContext(readingArea: area, textBox: text, read: "Go to the docks", translation: "Limanlara git")
        }
        let layer = Self.redLayer()
        rec.overlay = { layer }
        rec.offer(Self.flat())
        rec.drain()
        let names = try FileManager.default.contentsOfDirectory(atPath: root.path)
        let c = try XCTUnwrap(names.first { $0.hasPrefix("c-") }, "c- karesi yazılmalı")
        let f = try XCTUnwrap(names.first { $0.hasPrefix("f-") })
        XCTAssertEqual(String(c.dropFirst(2)), String(f.dropFirst(2)), "aynı zaman adı")
        XCTAssertTrue(names.contains { $0.hasPrefix("o-") && $0.hasSuffix(".png") }, "katman da yazılmalı")
        let clean = Pixels(try XCTUnwrap(DebugImageIO.read(root.appendingPathComponent(c))))
        let drawn = Pixels(try XCTUnwrap(DebugImageIO.read(root.appendingPathComponent(f))))
        XCTAssertEqual(clean.w, 1920)
        XCTAssertEqual(clean.h, 1080)
        let pts = Self.linePoints(w: 1920, h: 1080, boxes: [area, text] + DebugFrameRules.cornerBoxes)
        // Ölçüm doğru yere bakıyor mu: f- karesinde şerit ve kutular görünür.
        XCTAssertGreaterThan(pts.strip.filter { !drawn.isGray($0.0, $0.1) }.count, pts.strip.count / 2, "f- karesinde şerit var")
        XCTAssertGreaterThan(pts.edges.filter { !drawn.isGray($0.0, $0.1) }.count, 200, "f- karesinde kesik çizgiler var")
        // c- karesinde hiçbiri yok.
        XCTAssertEqual(pts.strip.filter { !clean.isGray($0.0, $0.1) }.count, 0, "c- karesinde üst şerit olmamalı")
        // Katmanın kırmızı bloğu hariç kenarlar gri.
        let red = CGRect(x: 1920 * 0.45 - 4, y: 1080 * 0.45 - 4, width: 1920 * 0.1 + 8, height: 1080 * 0.1 + 8)
        let dirty = pts.edges.filter { !red.contains(CGPoint(x: $0.0, y: $0.1)) && !clean.isGray($0.0, $0.1) }
        XCTAssertEqual(dirty.count, 0, "c- karesinde kesik çizgili kutu olmamalı: \(dirty.prefix(5))")
        // Bütün kare: kırmızı blok dışında her yer gri.
        var off = 0
        for y in stride(from: 0, to: 1080, by: 3) {
            for x in stride(from: 0, to: 1920, by: 3) where !red.contains(CGPoint(x: x, y: y)) && !clean.isGray(x, y) { off += 1 }
        }
        XCTAssertEqual(off, 0, "c- karesinde katman dışında çizim olmamalı")
        let mid = clean.at(960, 540)
        XCTAssertGreaterThan(mid.0, 200, "TV katmanı c- karesinde")
        XCTAssertLessThan(mid.1, 60)
    }

    func testOverlayWrittenOnlyWhenChanged() throws {
        let rec = DebugFrameRecorder(folder: root) { DebugFrameContext(readingArea: nil, textBox: nil, read: "", translation: "") }
        let layer = Self.redLayer()
        rec.overlay = { layer }
        rec.offer(Self.flat(width: 640, height: 360))
        rec.drain()
        rec.requestSoon(now: Date().addingTimeInterval(-1))
        rec.offer(Self.flat(width: 640, height: 360))
        rec.drain()
        var names = try FileManager.default.contentsOfDirectory(atPath: root.path)
        XCTAssertEqual(names.filter { $0.hasPrefix("c-") }.count, 2)
        XCTAssertEqual(names.filter { $0.hasPrefix("o-") }.count, 1, "aynı katman yeniden yazılmaz")
        rec.overlay = nil
        rec.requestSoon(now: Date().addingTimeInterval(-1))
        rec.offer(Self.flat(width: 640, height: 360))
        rec.drain()
        names = try FileManager.default.contentsOfDirectory(atPath: root.path)
        XCTAssertEqual(names.filter { $0.hasPrefix("o-") }.count, 2, "katman kalkınca boş katman yazılır")
        let o = try XCTUnwrap(names.filter { $0.hasPrefix("o-") }.sorted().first.flatMap { DebugImageIO.read(root.appendingPathComponent($0)) })
        XCTAssertEqual(o.width, 1920)
        XCTAssertEqual(o.height, 1080)
    }

    /// `nino-debug kare`: 720p ham kare + o andaki katman → 1920×1080; saat verilince o ana en yakın kare ve o anki katman.
    func testStillIsFullHDFromRawAndLayer() throws {
        let t0 = Date(timeIntervalSince1970: 1_795_385_000)
        let empty = try XCTUnwrap(DebugCleanFrame.normalizedOverlay(nil))
        let red = try XCTUnwrap(DebugCleanFrame.normalizedOverlay(Self.redLayer()))
        func put(_ img: CGImage, _ prefix: String, _ d: Date, png: Bool = false) {
            DebugImageIO.write(img, to: root.appendingPathComponent("\(prefix)\(DebugCleanFrame.stamp(d)).\(png ? "png" : "jpg")"),
                               type: png ? .png : .jpeg, quality: png ? nil : 0.92)
        }
        put(empty, "o-", t0, png: true)
        put(red, "o-", t0.addingTimeInterval(4), png: true)
        for i in 0..<5 { put(Self.flat(width: 1280, height: 720), "r-", t0.addingTimeInterval(Double(i) * 2)) }

        // 00:00:02 civarı: katman henüz boş.
        let early = try DebugCleanFrame.still(frames: root, at: t0.addingTimeInterval(2.3))
        XCTAssertEqual(early.image.width, 1920)
        XCTAssertEqual(early.image.height, 1080)
        XCTAssertEqual(early.sourceSize.width, 1280)
        XCTAssertEqual(early.frameDate.timeIntervalSince1970, t0.timeIntervalSince1970 + 2, accuracy: 0.01)
        XCTAssertTrue(Pixels(early.image).isGray(960, 540), "o an katman boştu")
        // En yeni (şimdi): kırmızı katman.
        let now = try DebugCleanFrame.still(frames: root, at: nil)
        XCTAssertEqual(now.frameDate.timeIntervalSince1970, t0.timeIntervalSince1970 + 8, accuracy: 0.01)
        let px = Pixels(now.image)
        XCTAssertGreaterThan(px.at(960, 540).0, 200)
        XCTAssertTrue(px.isGray(100, 40), "şerit yok")
        XCTAssertNotNil(now.overlay)
        // Yazılan dosya 1920×1080 PNG.
        let out = root.appendingPathComponent("cikti", isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let url = out.appendingPathComponent(DebugCleanFrame.outputName(now.frameDate))
        XCTAssertTrue(DebugCleanFrame.write(now, to: url))
        let back = try XCTUnwrap(DebugImageIO.read(url))
        XCTAssertEqual(back.width, 1920)
        XCTAssertEqual(back.height, 1080)
        // Kapsam dışı: açık hata.
        XCTAssertThrowsError(try DebugCleanFrame.still(frames: root, at: t0.addingTimeInterval(-600))) { e in
            XCTAssertTrue("\(e)".contains("temiz ham kare yok"))
        }
        XCTAssertThrowsError(try DebugCleanFrame.still(frames: root.appendingPathComponent("yok"), at: nil))
    }

    /// Derlenmiş `nino-debug` aracının kendisi: `kare şimdi --cikti` 1920×1080 PNG yazar.
    func testNinoDebugToolWritesFullHDStill() throws {
        let products = Bundle(for: Self.self).bundleURL.deletingLastPathComponent()
        let tool = products.appendingPathComponent("nino-debug")
        guard FileManager.default.isExecutableFile(atPath: tool.path) else {
            throw XCTSkip("nino-debug derlenmemiş: \(tool.path)")
        }
        let logs = root.appendingPathComponent("logs", isDirectory: true)
        let frames = logs.appendingPathComponent("frames", isDirectory: true)
        let kayit = logs.appendingPathComponent("debug-kayit", isDirectory: true)
        try FileManager.default.createDirectory(at: frames, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: kayit, withIntermediateDirectories: true)
        let d = Date()
        DebugImageIO.write(Self.flat(width: 1280, height: 720), to: frames.appendingPathComponent("r-\(DebugCleanFrame.stamp(d)).jpg"),
                           type: .jpeg, quality: 0.92)
        DebugImageIO.write(DebugCleanFrame.normalizedOverlay(Self.redLayer())!,
                           to: frames.appendingPathComponent("o-\(DebugCleanFrame.stamp(d)).png"), type: .png)
        let out = root.appendingPathComponent("cikti", isDirectory: true)
        let p = Process()
        p.executableURL = tool
        p.arguments = ["kare", "şimdi", "--kok", kayit.path, "--cikti", out.path]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        try p.run()
        p.waitUntilExit()
        let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        XCTAssertEqual(p.terminationStatus, 0, text)
        let files = try FileManager.default.contentsOfDirectory(atPath: out.path).filter { $0.hasSuffix(".png") }
        XCTAssertEqual(files.count, 1, text)
        let img = try XCTUnwrap(DebugImageIO.read(out.appendingPathComponent(files[0])))
        XCTAssertEqual(img.width, 1920)
        XCTAssertEqual(img.height, 1080)
        XCTAssertTrue(text.contains("1920×1080"), text)
    }

    func testNamesMomentsAndRetention() throws {
        let d = Date(timeIntervalSince1970: 1_795_385_337.526)
        let name = "c-\(DebugFrameRules.stamp(d)).jpg"
        XCTAssertEqual(try XCTUnwrap(DebugCleanFrame.date(fromName: name)).timeIntervalSince1970, d.timeIntervalSince1970, accuracy: 0.001)
        XCTAssertEqual(DebugCleanFrame.stamp(d), DebugFrameRules.stamp(d))

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        let now = cal.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: 1, minute: 10))!
        XCTAssertEqual(DebugCleanFrame.parseMoment(["şimdi"], now: now, calendar: cal), .some(nil))
        XCTAssertEqual(DebugCleanFrame.parseMoment([], now: now, calendar: cal), .some(nil))
        let at = try XCTUnwrap(DebugCleanFrame.parseMoment(["01:08:57"], now: now, calendar: cal) ?? nil)
        XCTAssertEqual(DebugCleanFrame.stamp(at), "2026-11-22T22-08-57.000Z", "yerel saat UTC adına çevrilir")
        let yesterday = try XCTUnwrap(DebugCleanFrame.parseMoment(["23:59:00"], now: now, calendar: cal) ?? nil)
        XCTAssertLessThan(yesterday, now, "ileri saat dün demek")
        XCTAssertNil(DebugCleanFrame.parseMoment(["yarın"], now: now, calendar: cal))

        // c- 60 tutulur; f-/r- 120.
        var names: [String] = []
        for i in 0..<70 { names.append(String(format: "c-2026-11-22T10-00-%03d.jpg", i)) }
        let gone = DebugFrameRules.filesToDelete(names)
        XCTAssertEqual(gone.count, 10)
        XCTAssertEqual(gone.first, "c-2026-11-22T10-00-000.jpg")
        // Katman: en eski ham kareden öncekilerin yalnız sonuncusu kalır.
        let o = ["o-2026-11-22T10-00-00.000Z.png", "o-2026-11-22T10-00-05.000Z.png", "o-2026-11-22T10-00-20.000Z.png"]
        let since = DebugCleanFrame.date(fromName: "r-2026-11-22T10-00-10.000Z.jpg")
        XCTAssertEqual(DebugCleanFrame.overlaysToDelete(o, since: since), ["o-2026-11-22T10-00-00.000Z.png"])
        XCTAssertEqual(DebugCleanFrame.overlaysToDelete(o, since: nil, cap: 2), ["o-2026-11-22T10-00-00.000Z.png"])
        // Bayt sınırı: önce c-, sonra f-/r- çifti; o- silinmez.
        let sizes: [String: Int64] = ["c-a.jpg": 10, "c-b.jpg": 10, "f-a.jpg": 30, "r-a.jpg": 30, "f-b.jpg": 30, "r-b.jpg": 30, "o-a.png": 5]
        XCTAssertEqual(DebugFrameRules.filesOverLimit(sizes, limit: 200), [])
        XCTAssertEqual(DebugFrameRules.filesOverLimit(sizes, limit: 140), ["c-a.jpg"])
        XCTAssertEqual(DebugFrameRules.filesOverLimit(sizes, limit: 100), ["c-a.jpg", "c-b.jpg", "f-a.jpg", "r-a.jpg"])
    }
}
