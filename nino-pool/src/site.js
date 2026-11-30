// SPDX-License-Identifier: AGPL-3.0-only
// ninogametranslator.com ziyaretçi sayacı. Site her sayfa açılışında POST /v1/site-hit yollar (gövde düz metin JSON:
// {lang, ref}; ön istek gerekmez). Çerez ve IP saklanmaz: tekil ziyaretçi, IP + tarayıcı bilgisi + dönemin tuzlanmış
// özetiyle sayılır (gün ve ay ayrı özet; birbirine bağlanamaz). Botlar sayılmaz.
import { saltedDigest } from "./key.js";

const LANGS = new Set(["tr", "en", "ar", "ja", "id", "hi", "vi", "th", "nl", "ur", "ms", "bn", "fil", "tl"]);
const BOT = /bot|crawl|spider|slurp|preview|facebookexternalhit|embedly|headless|lighthouse|monitor|curl|wget|python|httpclient/i;

/** Gelinen sitenin kısa adı (yalnız alan adı; kendi sitemiz ve boş "doğrudan"). */
export function refName(ref) {
  try {
    const host = new URL(String(ref || "")).hostname.replace(/^www\./, "").toLowerCase();
    if (!host || host.endsWith("ninogametranslator.com")) return "doğrudan";
    if (host === "t.co" || host === "x.com" || host === "twitter.com") return "x.com";
    if (/(^|\.)google\./.test(host)) return "google";
    if (/(^|\.)facebook\.com$|^fb\.|^l\.facebook/.test(host)) return "facebook";
    if (/(^|\.)instagram\.com$/.test(host)) return "instagram";
    if (/(^|\.)youtube\.com$|^youtu\.be$/.test(host)) return "youtube";
    if (/(^|\.)tiktok\.com$/.test(host)) return "tiktok";
    return host.slice(0, 60);
  } catch {
    return "doğrudan";
  }
}

export async function recordSiteHit(db, env, request, body, now) {
  const ua = request.headers.get("user-agent") || "";
  if (!ua || BOT.test(ua)) return;
  const ip = request.headers.get("cf-connecting-ip") || "";
  const day = Math.floor(now / 86400);
  const d = new Date(now * 1000);
  const month = d.getUTCFullYear() * 100 + d.getUTCMonth() + 1;
  const salt = env.INSTALL_SALT ?? "";
  const dayKey = await saltedDigest(`${ip}|${ua}|d${day}`, salt);
  const monthKey = await saltedDigest(`${ip}|${ua}|m${month}`, salt);
  const lang = LANGS.has(body?.lang) ? (body.lang === "fil" ? "tl" : body.lang) : "?";
  const ref = refName(body?.ref);

  const insSeen = "INSERT OR IGNORE INTO site_seen (period, visitor, at) VALUES (?1, ?2, ?3)";
  const [newDay, newMonth] = await db.batch([
    db.prepare(insSeen).bind(`d${day}`, dayKey, now),
    db.prepare(insSeen).bind(`m${month}`, monthKey, now),
  ]);
  const freshDay = (newDay?.meta?.changes ?? 0) > 0 ? 1 : 0;
  const freshMonth = (newMonth?.meta?.changes ?? 0) > 0 ? 1 : 0;
  const part = "INSERT INTO site_parts (day, kind, name, n) VALUES (?1, ?2, ?3, 1) ON CONFLICT (day, kind, name) DO UPDATE SET n = n + 1";
  const stmts = [
    db.prepare("INSERT INTO site_daily (day, views, visitors) VALUES (?1, 1, ?2) ON CONFLICT (day) DO UPDATE SET views = views + 1, visitors = visitors + ?2")
      .bind(day, freshDay),
    db.prepare(part).bind(day, "lang", lang),
  ];
  // Gelinen site yalnız günün ilk açılışında sayılır (sayfa içi gezinme "doğrudan" görünmesin).
  if (freshDay) stmts.push(db.prepare(part).bind(day, "ref", ref));
  if (freshMonth) stmts.push(db.prepare("INSERT INTO site_monthly (month, visitors) VALUES (?1, 1) ON CONFLICT (month) DO UPDATE SET visitors = visitors + 1").bind(month));
  await db.batch(stmts);
}

/** Eski özetleri siler (zamanlanmış iş): günlükler 2 gün, aylıklar 40 gün. */
export async function pruneSiteSeen(db, now) {
  await db.prepare("DELETE FROM site_seen WHERE (period LIKE 'd%' AND at < ?1) OR (period LIKE 'm%' AND at < ?2)")
    .bind(now - 2 * 86400, now - 40 * 86400).run();
}

/** Panel için: bugün, bu ay, son 30 gün, dil ve gelinen site kırılımı (30 gün). */
export async function siteStats(db, now) {
  try {
    const day = Math.floor(now / 86400);
    const d = new Date(now * 1000);
    const month = d.getUTCFullYear() * 100 + d.getUTCMonth() + 1;
    const [today, monthRow, daily, monthViews, langs, refs] = await Promise.all([
      db.prepare("SELECT views, visitors FROM site_daily WHERE day = ?").bind(day).first(),
      db.prepare("SELECT visitors FROM site_monthly WHERE month = ?").bind(month).first(),
      db.prepare("SELECT day, views, visitors FROM site_daily WHERE day > ? ORDER BY day").bind(day - 30).all(),
      db.prepare("SELECT COALESCE(SUM(views), 0) AS n FROM site_daily WHERE day >= ?").bind(Math.floor(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), 1) / 86400000)).first("n"),
      db.prepare("SELECT name, SUM(n) AS n FROM site_parts WHERE kind = 'lang' AND day > ? GROUP BY name ORDER BY n DESC").bind(day - 30).all(),
      db.prepare("SELECT name, SUM(n) AS n FROM site_parts WHERE kind = 'ref' AND day > ? GROUP BY name ORDER BY n DESC LIMIT 12").bind(day - 30).all(),
    ]);
    return {
      today: { views: today?.views ?? 0, visitors: today?.visitors ?? 0 },
      month: { views: monthViews ?? 0, visitors: monthRow?.visitors ?? 0 },
      daily: daily.results,
      langs: langs.results,
      refs: refs.results,
    };
  } catch {
    return null;
  }
}
