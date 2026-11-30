// SPDX-License-Identifier: AGPL-3.0-only
import { test } from "node:test";
import assert from "node:assert/strict";
import { makeD1 } from "./d1-shim.js";
import { handle } from "../src/worker.js";
import { refName } from "../src/site.js";

const SITE = "https://ninogametranslator.com";
const NOW = 1796000000;
const UA = "Mozilla/5.0 (Macintosh) Safari/605";
const hit = (env, { ip = "203.0.113.1", ua = UA, origin = SITE, lang = "tr", ref = "", now = NOW } = {}) =>
  handle(new Request("http://pool/v1/site-hit", { method: "POST", body: JSON.stringify({ lang, ref }),
    headers: { origin, "cf-connecting-ip": ip, "user-agent": ua, "content-type": "text/plain" } }), env, now);

test("ziyaret: aynı kişi günde bir ziyaretçi, her açılış bir görüntüleme; botlar ve yabancı adres sayılmaz", async () => {
  const env = { DB: makeD1(), INSTALL_SALT: "tuz", EXPORT_TOKEN: "t" };
  assert.equal((await hit(env, { ref: "https://t.co/abc" })).status, 204);
  await hit(env);
  await hit(env, { ip: "198.51.100.2", lang: "ar", ref: "https://www.google.com/" });
  await hit(env, { ua: "Googlebot/2.1" });
  assert.equal((await hit(env, { origin: "https://kotu.example" })).status, 403);
  const day = Math.floor(NOW / 86400);
  const row = await env.DB.prepare("SELECT views, visitors FROM site_daily WHERE day = ?").bind(day).first();
  assert.deepEqual({ ...row }, { views: 3, visitors: 2 });
  const stats = await (await handle(new Request("http://pool/v1/stats", { headers: { authorization: "Bearer t" } }), { ...env, STATS_GITHUB: "0" }, NOW)).json();
  assert.equal(stats.site.today.visitors, 2);
  assert.equal(stats.site.month.visitors, 2);
  assert.deepEqual(stats.site.refs.map((r) => r.name).sort(), ["google", "x.com"]);
  assert.equal(stats.site.langs.find((l) => l.name === "tr").n, 2);
  // Ertesi gün aynı kişi yeniden günlük ziyaretçi; ay içinde aylık sayıya yeniden girmez.
  await hit(env, { now: NOW + 86400 });
  const next = await (await handle(new Request("http://pool/v1/stats", { headers: { authorization: "Bearer t" } }), { ...env, STATS_GITHUB: "0" }, NOW + 86400)).json();
  assert.equal(next.site.today.visitors, 1);
});

test("gelinen site adı kısaltılır", () => {
  assert.equal(refName("https://t.co/x"), "x.com");
  assert.equal(refName("https://www.google.com.tr/search"), "google");
  assert.equal(refName(""), "doğrudan");
  assert.equal(refName("https://ninogametranslator.com/ar/"), "doğrudan");
  assert.equal(refName("https://m.facebook.com/"), "facebook");
});
