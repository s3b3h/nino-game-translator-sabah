// SPDX-License-Identifier: AGPL-3.0-only
// Sitenin dil sayfalarını üretir: src/page.html kalıbı + i18n/<dil>.json → public/index.html (Türkçe) ve public/<dil>/index.html.
// Çalıştırma: node site/build.mjs   (sonra: cd site && npx wrangler deploy)
import { readFileSync, writeFileSync, mkdirSync, existsSync } from "node:fs";
import { createHash } from "node:crypto";

const root = new URL(".", import.meta.url);
const read = (p) => readFileSync(new URL(p, root), "utf8");
const SITE = "https://ninogametranslator.com";

// Sitenin dilleri: önce Türkçe, sonra İngilizce, sonra Nino'nun öbür çeviri dilleri (uygulamadaki sırayla).
const LANGS = [
  { code: "tr", native: "Türkçe", locale: "tr_TR" },
  { code: "en", native: "English", locale: "en_US" },
  { code: "ar", native: "العربية", locale: "ar_AR", rtl: true },
  { code: "ja", native: "日本語", locale: "ja_JP" },
  { code: "id", native: "Bahasa Indonesia", locale: "id_ID" },
  { code: "hi", native: "हिन्दी", locale: "hi_IN" },
  { code: "vi", native: "Tiếng Việt", locale: "vi_VN" },
  { code: "th", native: "ไทย", locale: "th_TH" },
  { code: "nl", native: "Nederlands", locale: "nl_NL" },
  { code: "ur", native: "اردو", locale: "ur_PK", rtl: true },
  { code: "ms", native: "Bahasa Melayu", locale: "ms_MY" },
  { code: "bn", native: "বাংলা", locale: "bn_BD" },
  { code: "tl", native: "Filipino", locale: "fil_PH", html: "fil" },
];
// Nino'nun çeviri dilleri (İngilizce hedef dil değildir).
const TARGETS = LANGS.filter((l) => l.code !== "en");

// Kahramandaki TV'de dönen altyazı: oyundaki aynı cümle her dilde. Sayfanın dili önce gelir.
const DEMO = {
  tr: "Aradığınız kişiye şu anda ulaşılamıyor.<br>Lütfen daha sonra tekrar deneyin. Hoşça kalın.",
  ar: "الشخص الذي تتصل به غير متاح حاليًا.<br>يرجى المحاولة لاحقًا. مع السلامة.",
  ja: "おかけになった方は、現在電話に出ることができません。<br>しばらくしてからおかけ直しください。さようなら。",
  id: "Orang yang Anda hubungi sedang tidak dapat dihubungi.<br>Silakan coba lagi nanti. Sampai jumpa.",
  hi: "आप जिस व्यक्ति को कॉल कर रहे हैं, वह अभी उपलब्ध नहीं है।<br>कृपया बाद में पुनः प्रयास करें। अलविदा।",
  vi: "Thuê bao quý khách vừa gọi hiện không liên lạc được.<br>Vui lòng gọi lại sau. Tạm biệt.",
  nl: "De persoon die u belt is momenteel niet bereikbaar.<br>Probeer het later opnieuw. Tot ziens.",
  th: "ไม่สามารถติดต่อเลขหมายที่ท่านเรียกได้ในขณะนี้<br>กรุณาลองใหม่อีกครั้ง ลาก่อน",
  ur: "آپ جس شخص کو کال کر رہے ہیں وہ اس وقت دستیاب نہیں۔<br>براہ کرم بعد میں دوبارہ کوشش کریں۔ خدا حافظ۔",
  ms: "Orang yang anda hubungi tidak dapat dihubungi sekarang.<br>Sila cuba lagi kemudian. Selamat tinggal.",
  bn: "আপনি যাকে কল করছেন তাকে এই মুহূর্তে পাওয়া যাচ্ছে না।<br>অনুগ্রহ করে পরে আবার চেষ্টা করুন। বিদায়।",
  tl: "Hindi makontak ang taong tinatawagan mo sa ngayon.<br>Pakisubukang muli mamaya. Paalam.",
};
// Telefon çerçevelerindeki ekran görüntüleri: dilin kendi ekranı varsa o (şimdilik yalnız Arapça), yoksa Türkçe arayüz.
const PHONES = { ar: { hero: "ar-karsilama.webp", devices: "ar-ana.webp" } };
const DEMO_ORDER = ["tr", "ar", "ja", "id", "hi", "vi", "nl", "th", "ur", "ms", "bn", "tl"];

const url = (code) => (code === "tr" ? `${SITE}/` : `${SITE}/${code}/`);
const path = (code) => (code === "tr" ? "/" : `/${code}/`);
const byCode = Object.fromEntries(LANGS.map((l) => [l.code, l]));
const htmlLang = (l) => l.html || l.code;
const attr = (s) => String(s).replace(/&/g, "&amp;").replace(/"/g, "&quot;").replace(/</g, "&lt;");

// İndirme sayısı (sunucunun site sayacı): sayfaya yazılır, sayfa açılınca chat.js güncel değerle değiştirir. Binlik
// basamağa yuvarlanır ("16.000+"). Sunucuya ulaşılamazsa son bilinen değer.
let downloads = 16000;
try {
  const r = await fetch("https://nino-pool.y-demirbag2506.workers.dev/v1/site-stats");
  const n = Number((await r.json()).downloads);
  if (n > 0) downloads = n;
} catch { /* son bilinen değer */ }
const downloadsText = (lang) => new Intl.NumberFormat(lang, { numberingSystem: "latn" }).format(Math.floor(downloads / 1000) * 1000) + "+";
// Google Analytics ölçüm kimliği (G-…). Boşken hiçbir şey yüklenmez ve izin penceresi çıkmaz.
const GA_ID = "G-7WPQMP68RZ";
const css = read("src/site.css");
const cssVersion = createHash("sha256").update(css).digest("hex").slice(0, 10);
writeFileSync(new URL("public/site.css", root), css);

const template = read("src/page.html");
const base = JSON.parse(read("i18n/tr.json"));
let problems = 0;

for (const lang of LANGS) {
  const file = new URL(`i18n/${lang.code}.json`, root);
  if (!existsSync(file)) { console.log(`atlandı (çeviri yok): ${lang.code}`); continue; }
  const t = JSON.parse(readFileSync(file, "utf8"));
  for (const k of Object.keys(base)) if (!(k in t)) { console.log(`${lang.code}: eksik anahtar ${k}`); problems++; }
  const s = { ...base, ...t, lang_names: { ...base.lang_names, ...(t.lang_names || {}) } };
  const flag = lang.code;

  // Dil seçici
  const picker = [
    `<details class="lp">`,
    `<summary aria-label="${attr(s.picker_label)}"><img src="/img/bayrak/${flag}.svg" alt="" width="24" height="16"><span>${lang.code.toUpperCase()}</span></summary>`,
    `<div class="lp-menu" role="list">`,
    ...LANGS.map((l) => `<a role="listitem" href="${path(l.code)}" lang="${htmlLang(l)}" hreflang="${l.code}"${l.code === lang.code ? ' aria-current="page"' : ""}><img src="/img/bayrak/${l.code}.svg" alt="" width="24" height="16">${l.native}</a>`),
    `</div></details>`,
  ].join("\n        ");

  // TV'deki altyazı: sayfanın dili Nino'nun bir çeviri diliyse yalnız o dil, sabit. İngilizce sayfada diller sırayla döner.
  const order = DEMO[lang.code] ? [lang.code] : DEMO_ORDER.filter((c) => DEMO[c]);
  const still = order.length === 1;
  const subs = order.map((c, i) => {
    const l = byCode[c];
    const dir = l.rtl ? ' dir="rtl"' : "";
    return `            <div class="sub${still ? " still" : ""}"${i ? ' aria-hidden="true"' : ""}><span class="tag"><img src="/img/bayrak/${c}.svg" alt="" width="30" height="20">${l.native}</span><p lang="${htmlLang(l)}"${dir}>${DEMO[c]}</p></div>`;
  }).join("\n");

  // Dil kartları: sayfanın dili (çeviri diliyse) vurgulu ve önde; İngilizce sayfada Türkçe öne.
  const firstCode = TARGETS.some((l) => l.code === lang.code) ? lang.code : "tr";
  const cards = [firstCode, ...TARGETS.map((l) => l.code).filter((c) => c !== firstCode)].map((c) => {
    const l = byCode[c];
    const first = c === firstCode;
    let sub = s.lang_names[c] || "";
    if (first) sub = lang.code === "tr" || lang.code === "en" ? (c === "tr" && lang.code === "tr" ? s.lang_first_note : sub) : s.lang_yours;
    return `      <div class="lang${first ? " first" : ""}"><img src="/img/bayrak/${c}.svg" alt="" width="36" height="24"><div><b lang="${htmlLang(l)}">${l.native}</b><span>${sub}</span></div></div>`;
  }).join("\n");

  const alternates = [
    ...LANGS.map((l) => `<link rel="alternate" hreflang="${l.code}" href="${url(l.code)}">`),
    `<link rel="alternate" hreflang="x-default" href="${url("tr")}">`,
  ].join("\n");

  let arLink = "";
  if (lang.code === "tr") arLink = `      <p class="small" style="margin-top:14px" lang="ar" dir="rtl"><a href="/ar/kurulum">دليل التثبيت بالعربية ›</a></p>`;
  if (lang.code === "ar") arLink = `      <p class="small" style="margin-top:14px"><a href="/ar/kurulum">دليل التثبيت خطوة بخطوة ›</a></p>`;

  const gen = {
    lang: htmlLang(lang), dir: lang.rtl ? "rtl" : "ltr", canonical: url(lang.code), og_locale: lang.locale,
    home: path(lang.code), css_version: cssVersion, flag, picker, subs, lang_cards: cards, alternates,
    phone_hero: PHONES[lang.code]?.hero || "iphone-ana.webp", phone_devices: PHONES[lang.code]?.devices || "iphone-ana.webp",
    downloads_text: downloadsText(htmlLang(lang)),
    ga_id: GA_ID,
    ...(GA_ID ? {} : { privacy_site: "" }),
    ar_link: arLink, privacy_anchor: lang.code === "tr" ? "" : "#english",
  };

  // Öznitelik içindeki yer tutucular kaçışlı, gövdedekiler HTML olarak konur.
  let out = template.replace(/"\{\{(\w+)\}\}"/g, (_, k) => `"${attr(k in gen ? gen[k] : s[k] ?? "")}"`);
  out = out.replace(/\{\{(\w+)\}\}/g, (m, k) => {
    if (k in gen) return gen[k];
    if (typeof s[k] === "string") return s[k];
    console.log(`${lang.code}: bilinmeyen yer tutucu ${m}`); problems++; return "";
  });

  const dest = lang.code === "tr" ? new URL("public/index.html", root) : new URL(`public/${lang.code}/index.html`, root);
  if (lang.code !== "tr") mkdirSync(new URL(`public/${lang.code}/`, root), { recursive: true });
  writeFileSync(dest, out);
  console.log(`yazıldı: ${path(lang.code)}`);
}
if (problems) { console.log(`${problems} sorun`); process.exitCode = 1; }
