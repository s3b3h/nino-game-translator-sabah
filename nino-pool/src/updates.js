// SPDX-License-Identifier: AGPL-3.0-only
// Uygulamaların güncelleme bilgisi (/v1/config içindeki `update`): en düşük çalışabilen sürüm (min, altındaki uygulama
// zorunlu güncelleme ekranı gösterir), en yeni sürüm (latest, önerilen güncelleme), indirme adresi/boyutu ve notlar.
// Tek yerden değişir: wrangler.toml'daki UPDATE_JSON (yayın günü yalnız orası değiştirilip yayınlanır). Eksik alanlar
// aşağıdaki varsayılanlardan gelir; varsayılanlar canlıdaki sürümlerdir (min = latest), kimse engellenmez.

const NOTES = { tr: "", ar: "", en: "" };
export const UPDATE_DEFAULTS = {
  ios: { min: "4.0.6", latest: "4.0.6", url: "https://testflight.apple.com/join/1K3Q1KXp", size: 0, notes: NOTES },
  android: { min: "4.0.6", latest: "4.0.6", size: 0, notes: NOTES },
  mac: { min: "4.0.6", latest: "4.0.6", size: 0, notes: NOTES },
  windows: { min: "4.0.6", latest: "4.0.6", size: 0, notes: NOTES },
  tv: { min: "4.0.3", latest: "4.0.3" },
};

const VERSION = /^\d+(\.\d+){0,3}$/;

function clean(defaults, value) {
  const out = { ...defaults };
  if (!value || typeof value !== "object") return out;
  for (const key of ["min", "latest"]) if (typeof value[key] === "string" && VERSION.test(value[key])) out[key] = value[key];
  if ("url" in defaults && typeof value.url === "string" && /^https:\/\//.test(value.url)) out.url = value.url;
  if ("size" in defaults && Number.isFinite(Number(value.size)) && Number(value.size) >= 0) out.size = Number(value.size);
  if ("notes" in defaults && value.notes && typeof value.notes === "object") {
    out.notes = { ...defaults.notes };
    for (const lang of Object.keys(value.notes)) if (typeof value.notes[lang] === "string") out.notes[lang] = value.notes[lang].slice(0, 2000);
  }
  // min, latest'ten büyük olamaz (yanlış yazım bütün kullanıcıları kilitlemesin).
  if (compareVersions(out.min, out.latest) > 0) out.min = out.latest;
  return out;
}

/** "4.0.10" > "4.0.9"; eksik parça 0 sayılır. */
export function compareVersions(a, b) {
  const pa = String(a).split(".").map(Number), pb = String(b).split(".").map(Number);
  for (let i = 0; i < Math.max(pa.length, pb.length); i++) {
    const d = (pa[i] ?? 0) - (pb[i] ?? 0);
    if (d) return Math.sign(d);
  }
  return 0;
}

/** `update` alanı: UPDATE_JSON (metin ya da nesne) + varsayılanlar. Bozuk JSON'da varsayılanlar. */
export function updateConfig(env) {
  let given = env?.UPDATE_JSON ?? null;
  if (typeof given === "string") {
    try { given = JSON.parse(given); } catch { given = null; }
  }
  const out = {};
  for (const [platform, defaults] of Object.entries(UPDATE_DEFAULTS)) out[platform] = clean(defaults, given?.[platform]);
  return out;
}
