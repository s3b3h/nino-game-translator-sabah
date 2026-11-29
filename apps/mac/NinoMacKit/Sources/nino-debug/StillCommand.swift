// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation
import NinoDebugKit

/// `nino-debug kare [şimdi|HH:MM:SS] --cikti <klasör>`: çizgisiz tam çözünürlüklü kare (PS5 + TV katmanı, 1920×1080
/// PNG). Ham kareler ve katmanlar kayıt kökünün yanındaki `frames/` klasöründen okunur (yalnız okur).
enum StillCommand {
    static func run(_ args: [String], layout: DebugRecordLayout, out: URL?) -> Never {
        guard let moment = DebugCleanFrame.parseMoment(args, now: Date()) else {
            fail("Zaman anlaşılmadı: \(args.joined(separator: " ")) (şimdi ya da HH:MM:SS)")
        }
        let frames = layout.root.deletingLastPathComponent().appendingPathComponent("frames", isDirectory: true)
        let still: DebugCleanFrame.Still
        do {
            still = try DebugCleanFrame.still(frames: frames, at: moment)
        } catch {
            fail("\(error)")
        }
        let dir = out ?? layout.outputFolder.appendingPathComponent("kare", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(DebugCleanFrame.outputName(still.frameDate))
        guard DebugCleanFrame.write(still, to: url) else { fail("Yazılamadı: \(url.path)") }
        print("Kare: \(url.path) (\(still.image.width)×\(still.image.height))")
        print("Ham kare: \(still.source.lastPathComponent) (\(still.sourceSize.width)×\(still.sourceSize.height))")
        if still.sourceSize.width < DebugCleanFrame.width {
            print("Not: PS5 görüntüsü bu anda \(still.sourceSize.width)×\(still.sourceSize.height) geliyordu; 1920×1080'e büyütüldü.")
        }
        if let o = still.overlay {
            print("TV katmanı: \(o.lastPathComponent)")
        } else {
            print("TV katmanı: o an için kayıtlı katman yok (yalnız PS5 karesi).")
        }
        if moment == nil, Date().timeIntervalSince(still.frameDate) > 10 {
            print("Uyarı: en yeni kare \(Int(Date().timeIntervalSince(still.frameDate))) sn önce; Nino şu an kare yazmıyor olabilir.")
        }
        exit(0)
    }
}
