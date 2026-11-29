// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import Foundation

/// Nino'nun kendi örnek altyazıları (oyun metni değil): karşılama sahnesi ve PS5'siz deneme.
enum SampleLines {
    struct Line: Equatable, Sendable {
        let source: String
        let translation: String
    }

    private static let six: [(en: String, tr: String, ar: String)] = [
        ("Are you listening to me?", "Beni dinliyor musun?", "هل تستمع إليّ؟"),
        ("We need to get out of here, now.", "Hemen buradan çıkmamız lazım.", "علينا الخروج من هنا الآن."),
        ("Keep your head down and follow me.", "Başını eğ ve beni takip et.", "اخفض رأسك واتبعني."),
        ("I'll meet you at the docks tonight.", "Bu gece seninle limanda buluşuruz.", "سألقاك عند الميناء الليلة."),
        ("Nobody leaves until the job is done.", "İş bitmeden kimse bir yere gitmiyor.", "لن يغادر أحد قبل انتهاء المهمة."),
        ("Trust me, I've done this before.", "Bana güven, bunu daha önce yaptım.", "ثق بي، فعلت هذا من قبل."),
    ]

    private static let threeSources = ["Who's there?", "They're coming. Stay out of sight.", "Get to the rooftop. Now!"]

    private static let three: [String: [String]] = [
        "hi": ["वहाँ कौन है?", "वे आ रहे हैं। नज़रों से दूर रहो।", "छत पर जाओ। अभी!"],
        "id": ["Siapa di sana?", "Mereka datang. Jangan sampai terlihat.", "Naik ke atap. Sekarang!"],
        "th": ["ใครอยู่ตรงนั้น?", "พวกมันมาแล้ว อย่าให้ใครเห็น", "ขึ้นไปบนดาดฟ้า เดี๋ยวนี้!"],
        "vi": ["Ai ở đó?", "Chúng đang đến. Đừng để bị nhìn thấy.", "Lên sân thượng. Ngay!"],
        "ur": ["وہاں کون ہے؟", "وہ آ رہے ہیں۔ نظروں سے دور رہو۔", "چھت پر جاؤ۔ ابھی!"],
        "bn": ["ওখানে কে?", "ওরা আসছে। চোখের আড়ালে থাকো।", "ছাদে যাও। এখনই!"],
        "ms": ["Siapa di sana?", "Mereka datang. Jangan sampai dilihat.", "Naik ke bumbung. Sekarang!"],
        "tl": ["Sino'ng nandiyan?", "Paparating na sila. Huwag kang magpapakita.", "Umakyat ka sa bubong. Ngayon na!"],
        "nl": ["Wie is daar?", "Ze komen eraan. Blijf uit het zicht.", "Ga naar het dak. Nu!"],
        "ja": ["そこにいるのは誰だ？", "奴らが来る。見つからないように隠れろ。", "屋上へ行け。今すぐだ！"],
    ]

    /// Hedef dilin örnekleri: üç satırlık listesi olan dillerde o, yoksa Türkçe ya da Arapça altılı liste.
    static func lines(for target: String) -> [Line] {
        let code = Languages.normalized(target)
        if let list = three[code] {
            return zip(threeSources, list).map { Line(source: $0, translation: $1) }
        }
        let arabic = code == "ar"
        return six.map { Line(source: $0.en, translation: arabic ? $0.ar : $0.tr) }
    }

    /// Sıradaki satır.
    static func line(_ index: Int, for target: String) -> Line {
        let all = lines(for: target)
        return all[((index % all.count) + all.count) % all.count]
    }
}
