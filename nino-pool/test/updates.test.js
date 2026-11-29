// SPDX-License-Identifier: AGPL-3.0-only
// /v1/config › update: zorunlu/önerilen güncelleme bilgisi (src/updates.js, wrangler.toml UPDATE_JSON).
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { handle } from "../src/worker.js";
import { makeD1 } from "./d1-shim.js";
import { updateConfig, compareVersions, UPDATE_DEFAULTS } from "../src/updates.js";

test("şekil: ios/android/mac/windows {min, latest, size, notes}, ios url, tv {min, latest}; varsayılan kimseyi engellemez", () => {
  const u = updateConfig({});
  assert.deepEqual(Object.keys(u), ["ios", "android", "mac", "windows", "tv"]);
  for (const p of ["ios", "android", "mac", "windows"]) {
    assert.deepEqual(Object.keys(u[p]).filter((k) => k !== "url").sort(), ["latest", "min", "notes", "size"]);
    assert.deepEqual(Object.keys(u[p].notes), ["tr", "ar", "en"]);
    assert.equal(u[p].min, u[p].latest);
  }
  assert.match(u.ios.url, /^https:\/\//);
  assert.deepEqual(Object.keys(u.tv), ["min", "latest"]);
});

test("UPDATE_JSON tek yerden değiştirir; bozuk değerler yok sayılır; min latest'ten büyük olamaz", () => {
  const u = updateConfig({ UPDATE_JSON: JSON.stringify({
    ios: { min: "4.5.0", latest: "4.5.1", size: 52_000_000, notes: { tr: "Yeni robot", ar: "روبوت جديد" } },
    android: { min: "9.9.9", latest: "4.5.0" },
    mac: { min: "kötü", latest: 45, url: "http://x" },
    tv: { latest: "4.5.0" },
  }) });
  assert.deepEqual(u.ios, { min: "4.5.0", latest: "4.5.1", url: UPDATE_DEFAULTS.ios.url, size: 52_000_000, notes: { tr: "Yeni robot", ar: "روبوت جديد", en: "" } });
  assert.equal(u.android.min, "4.5.0");
  assert.deepEqual(u.mac, UPDATE_DEFAULTS.mac);
  assert.deepEqual(u.tv, { min: "4.0.3", latest: "4.5.0" });
  assert.deepEqual(updateConfig({ UPDATE_JSON: "{bozuk" }), updateConfig({}));
  assert.equal(compareVersions("4.0.10", "4.0.9"), 1);
  assert.equal(compareVersions("4.5", "4.5.0"), 0);
});

test("wrangler.toml'daki UPDATE_JSON geçerli ve /v1/config'de update alanı döner", async () => {
  const toml = readFileSync(new URL("../wrangler.toml", import.meta.url), "utf8");
  const raw = /UPDATE_JSON = """([\s\S]*?)"""/.exec(toml)[1];
  const fromToml = updateConfig({ UPDATE_JSON: raw });
  assert.deepEqual(fromToml, updateConfig(JSON.parse(raw) && { UPDATE_JSON: JSON.parse(raw) }));
  const res = await handle(new Request("http://pool/v1/config"), { DB: makeD1(), UPDATE_JSON: raw }, 1763300000);
  const body = await res.json();
  assert.equal(body.update.ios.latest, fromToml.ios.latest);
  assert.ok(body.minVersion, "eski alan duruyor");
});
