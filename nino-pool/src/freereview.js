// SPDX-License-Identifier: AGPL-3.0-only
// Nino: Claude kapalıyken (CLAUDE_ENABLED=0) gözden geçirilmemiş (tier 1) çevirileri ücretsiz zincirle (yalnız Gemini'nin
// ücretsiz modelleri, REVIEW_CHAIN) gözden geçirir. Ücretsiz modellerin gözden geçirmesi zayıf olduğu için:
//   - Model satırı değiştirirse yeni metin yalnız korumalardan (yer tutucular ⟦Tn⟧/⟦kelime⟧, konuşan etiketi, adlar,
//     uzunluk, yazı sistemi) geçerse yazılır; geçmezse satır tier 1 kalır.
//   - Gözden geçirilen satır tier 3 olur ("ücretsiz gözden geçirildi"); tier 2 elle/Claude ile gerçekten gözden geçirilmiş
//     satırlara ayrılır. Elle çeviri dalgaları tier 1 ve 3'ü alır; paketler tier'a bakmaz.
//   - Sıra: oyun, oluşturulma zamanı ve anahtar (dizin sırası); kalınan yer free_usage'da imleç (day "rc:<dil>") olarak
//     tutulur, korumadan geçemeyen satır her turda yeniden seçilmez; sona gelince baştan başlar.
// Kapatmak: FREE_REVIEW = "0".

import { askFree, freeChain, isPaid } from "./free.js";
import { batchChain } from "./batch.js";
import { claudeEnabled } from "./translate.js";

export const FREE_REVIEW_LIMITS = Object.freeze({
  /** Bir istekte satır (gözden geçirmede iki metin gider). */
  size: 25,
  /** Satırın havuza girmesinden bu kadar saniye sonra (toplu çeviri ve kopyalar otursun). */
  delay: 3600,
  /** Bir turun en uzun süresi (ms). */
  maxMs: 4 * 60 * 1000,
  timeoutMs: 60_000,
});

/** Gözden geçirmede kullanılacak servisler: REVIEW_CHAIN ya da toplu çeviri zincirinin ücretsiz modelleri. */
export function reviewChain(env) {
  if (env.REVIEW_CHAIN) return freeChain({ ...env, FREE_CHAIN: env.REVIEW_CHAIN }).filter((c) => !isPaid(c.provider, c.model));
  return batchChain(env).filter((c) => !isPaid(c.provider, c.model) && c.provider !== "deepl" && c.provider !== "workersai");
}

const PLACEHOLDER = /⟦[^⟧]*⟧/gu;
const LABEL = /^([^:\n]{1,30}):\s/u;
const ARABIC = /[؀-ۿ]/u;
/** Japon yazısı: hiragana, katakana, kanji. */
const JAPANESE = /[\u3040-\u30ff\u3400-\u4dbf\u4e00-\u9fff]/u;
/** Küfür izi: eski çeviride varken öneride yoksa küfür yumuşatılmış demektir (ücretsiz modellerin sık hatası). */
const SWEAR = {
  tr: /(sik|amına|amın|amcık|orospu|piç|göt|bok|kaltak|sürtük|yarra|taşak|\blan\b|lanet)/iu,
  ar: /(لعن|عاهر|قضيب|تبا|تبً|الجحيم|حقير|ابن ال|مؤخر|قذر|كس|ضاجع|خرا)/u,
  ja: /(クソ|くそ|糞|ちくしょう|チクショウ|畜生|てめえ|テメエ|野郎|ふざけ|ぶっ殺|くたばれ|ビッチ|売女|クズ|カス(?!タ))/u,
};

function bag(text, re) {
  return [...String(text).matchAll(re)].map((m) => m[0]).sort().join("\u0001");
}

/** İngilizcede büyük harfle başlayan, çeviride de aynen geçen adlar (Jason, Lucia, Vice City…). */
function namesKept(source, before) {
  const words = String(source).match(/\b\p{Lu}[\p{L}'’-]{2,}\b/gu) ?? [];
  return [...new Set(words)].filter((w) => before.includes(w));
}

/**
 * Model önerisi yazılabilir mi. Dönüş: "" (geçer) ya da sebep.
 * Yalnız değiştirilen satırlar için çağrılır.
 */
export function reviewGuard(source, before, after, lang) {
  const b = String(before).trim();
  const a = String(after).trim();
  if (!a) return "boş";
  if (bag(a, PLACEHOLDER) !== bag(b, PLACEHOLDER)) return "yer tutucu";
  const label = LABEL.exec(b)?.[1];
  if (label && !a.startsWith(`${label}:`)) return "etiket";
  for (const name of namesKept(source, b)) if (!a.includes(name)) return "ad";
  // Uzunluk: İngilizceye göre makul olmalı; kısa ve yumuşatılmış eski çevirinin düzeltmesi uzayabilir.
  const la = [...a].length;
  const ls = [...String(source)].length;
  const lb = [...b].length;
  // Japonca harf sayısıyla İngilizceden çok kısadır ("Where are you going?" → "どこへ行くの？"): alt sınır gevşek.
  const floor = lang === "ja" ? 0.12 : 0.3;
  if (la > Math.max(ls * 2.2, lb * 2) + 10 || la < Math.min(ls * floor, lb * 0.5)) return "uzunluk";
  if (a === String(source).trim() && b !== String(source).trim()) return "çevrilmemiş";
  if (lang === "ar" && ARABIC.test(b) && !ARABIC.test(a)) return "yazı";
  // Arapçada adlar Arap harfiyle yazılır: öneri Latin harfli sözcük eklemesin ("كيرك" → "Kirk").
  const latin = (t) => (t.match(/[A-Za-z]{2,}/g) ?? []).length;
  if (lang === "ar" && latin(a) > latin(b)) return "yazı";
  if (lang === "ja" && JAPANESE.test(b) && !JAPANESE.test(a)) return "yazı";
  if (/zenci|زنجي|黒んぼ|ニガー/iu.test(a)) return "sözcük";
  const swear = SWEAR[lang];
  if (swear && swear.test(b) && !swear.test(a)) return "küfür";
  if (/&(amp|quot|lt|gt|#\d+);/.test(a)) return "html";
  return "";
}

async function readCursor(db, lang) {
  const id = await db.prepare("SELECT id FROM free_usage WHERE day = ?").bind(`rc:${lang}`).first("id").catch(() => null);
  try {
    const c = JSON.parse(id ?? "null");
    if (c && typeof c.game === "string" && Number.isFinite(c.created) && typeof c.key === "string") return c;
  } catch { /* bozuk imleç: baştan */ }
  return { game: "", created: -1, key: "", wrapped: 0 };
}

async function writeCursor(db, lang, row, wrapped) {
  await db.prepare("DELETE FROM free_usage WHERE day = ?").bind(`rc:${lang}`).run();
  await db.prepare("INSERT INTO free_usage (day, id, units) VALUES (?, ?, 0)")
    .bind(`rc:${lang}`, JSON.stringify({ game: row.game ?? "", created: row.created, key: row.key, wrapped: wrapped ?? 0 })).run();
}

/**
 * Bir tur. Dönüş { reviewed, changed, rejected, chunks, failed, stopped? }. `ask` testlerde verilir.
 */
export async function freeReview(db, env, now, { ask = askFree, lang = "tr", maxChunks = 8, clock = () => Date.now() } = {}) {
  if (env.FREE_REVIEW === "0") return { reviewed: 0, changed: 0, rejected: 0, chunks: 0, failed: 0, stopped: "disabled" };
  if (claudeEnabled(env)) return { reviewed: 0, changed: 0, rejected: 0, chunks: 0, failed: 0, stopped: "claude" };
  const chain = reviewChain(env);
  if (chain.length === 0) return { reviewed: 0, changed: 0, rejected: 0, chunks: 0, failed: 0, stopped: "no_chain" };
  const started = clock();
  const cursor = await readCursor(db, lang);
  // Sıra (oyun, oluşturulma, anahtar): translations_review (tier, lang, game, created) dizinini izler; yalnız
  // istenen kadar satır okunur (oluşturulma sırasıyla sıralamak 100 binlerce satırı okuyup D1'i boğuyordu).
  const select = (game, created, key) => db.prepare(
    `SELECT key, game, source, text, created FROM translations
     WHERE tier = 1 AND lang = ?1 AND text <> '' AND copy_of IS NULL AND created < ?2
       AND (game > ?3 OR (game = ?3 AND (created > ?4 OR (created = ?4 AND key > ?5))))
     ORDER BY game, created, key LIMIT ${FREE_REVIEW_LIMITS.size * maxChunks}`,
  ).bind(lang, now - FREE_REVIEW_LIMITS.delay, game, created, key).all();
  let { results } = await select(cursor.game, cursor.created, cursor.key);
  // Sona gelindiyse günde en çok bir kez baştan (yeni satırlar sıranın önüne düşmüş olabilir); korumadan geçemeyenler
  // böylece her turda yeniden sorulmaz.
  // İlk tur (imleç yok) baştan başlamış sayılır.
  let wrapped = cursor.created < 0 && !cursor.game ? now : (cursor.wrapped ?? 0);
  if (results.length === 0 && (cursor.game || cursor.created >= 0) && now - wrapped >= 86400) {
    wrapped = now;
    ({ results } = await select("", -1, ""));
  }

  let reviewed = 0;
  let changed = 0;
  let rejected = 0;
  let chunks = 0;
  let failed = 0;
  let stopped;
  for (let i = 0; i < results.length; i += FREE_REVIEW_LIMITS.size) {
    if (clock() - started > FREE_REVIEW_LIMITS.maxMs) { stopped = "time"; break; }
    const part = results.slice(i, i + FREE_REVIEW_LIMITS.size);
    const answer = await ask(env, lang, part.map((r) => `${r.source} ⟶ ${r.text}`), [], {
      db, now: Math.floor(clock() / 1000), chain, timeout: FREE_REVIEW_LIMITS.timeoutMs, partial: true, review: true,
    });
    chunks++;
    if (!answer.texts) {
      failed++;
      // Servisler doluysa tur biter; imleç ilerlemez, satırlar sonraki turda yeniden denenir.
      stopped = "quota";
      break;
    }
    const kept = [];
    const updates = [];
    part.forEach((r, j) => {
      const t = answer.texts[j];
      if (typeof t !== "string") return; // bu satır cevapsız: tier 1 kalır
      const text = t.replace(/\s+/g, " ").trim();
      if (text === r.text.trim()) { kept.push(r.key); return; }
      if (reviewGuard(r.source, r.text, text, lang)) { rejected++; return; }
      updates.push({ k: r.key, t: text });
    });
    // Anahtar ve kopya ayrı sorgularda: "key … OR copy_of …" iki dizini birlikte kullanamaz, bütün dili tarar.
    // "+tier": planlayıcı translations_review (tier, lang) dizinine kaçıp bütün tier 1 satırlarını taramasın.
    if (kept.length) {
      const list = JSON.stringify(kept);
      await db.prepare(`UPDATE translations SET tier = 3 WHERE key IN (SELECT value FROM json_each(?2)) AND lang = ?1 AND +tier = 1`).bind(lang, list).run();
      await db.prepare(`UPDATE translations SET tier = 3 WHERE lang = ?1 AND copy_of IS NOT NULL AND copy_of IN (SELECT value FROM json_each(?2)) AND +tier = 1`).bind(lang, list).run();
    }
    if (updates.length) {
      const list = JSON.stringify(updates);
      await db.prepare(`UPDATE translations SET text = (SELECT json_extract(value, '$.t') FROM json_each(?2) WHERE json_extract(value, '$.k') = translations.key), tier = 3, updated = ?3
        WHERE key IN (SELECT json_extract(value, '$.k') FROM json_each(?2)) AND lang = ?1 AND +tier = 1`).bind(lang, list, now).run();
      await db.prepare(`UPDATE translations SET text = (SELECT json_extract(value, '$.t') FROM json_each(?2) WHERE json_extract(value, '$.k') = translations.copy_of), tier = 3, updated = ?3
        WHERE lang = ?1 AND copy_of IS NOT NULL AND copy_of IN (SELECT json_extract(value, '$.k') FROM json_each(?2)) AND +tier = 1`).bind(lang, list, now).run();
    }
    reviewed += kept.length + updates.length;
    changed += updates.length;
    const last = part[part.length - 1];
    await writeCursor(db, lang, last, wrapped);
  }
  return { reviewed, changed, rejected, chunks, failed, ...(stopped ? { stopped } : {}) };
}
