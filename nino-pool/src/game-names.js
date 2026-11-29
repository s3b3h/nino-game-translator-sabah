// Panelde oyun adları: aynı oyunun farklı kimlikleri tek satırda, okunur adla.
// ("gta-6", "gta6", "gta-vi", "grand-theft-auto-vi" → "GTA 6")
import { packTitle } from "./packs.js";

const ALIASES = [
  [/^(gta-?6|gta-?vi|grand-theft-auto-(vi|6))$/, "GTA 6"],
  [/^(gta-?5|gta-?v|grand-theft-auto-(v|5))$/, "GTA 5"],
  [/^(rdr-?2|red-dead-redemption-(2|ii))$/, "Red Dead Redemption 2"],
];

/** Oyun kimliğinden panelde gösterilecek ad; kimlik yoksa null. */
export function gameLabel(id) {
  if (id == null || String(id).trim() === "") return null;
  const key = String(id).trim().toLowerCase();
  for (const [re, name] of ALIASES) if (re.test(key)) return name;
  return packTitle(key);
}

/** Aynı ada düşen satırları birleştirir; `fields` toplanır, ilk alana göre çoktan aza sıralanır. */
export function mergeGames(rows, fields, limit) {
  const by = new Map();
  for (const r of rows ?? []) {
    const game = gameLabel(r.game);
    const k = game ?? "";
    const cur = by.get(k) ?? { game, ...Object.fromEntries(fields.map((f) => [f, 0])) };
    for (const f of fields) cur[f] += Number(r[f]) || 0;
    by.set(k, cur);
  }
  const out = [...by.values()].sort((a, b) => b[fields[0]] - a[fields[0]]);
  return limit ? out.slice(0, limit) : out;
}
