// SPDX-License-Identifier: AGPL-3.0-only
import { test } from "node:test";
import assert from "node:assert/strict";
import { makeD1 } from "./d1-shim.js";
import { freeReview, reviewGuard, reviewChain, FREE_REVIEW_LIMITS } from "../src/freereview.js";

const NOW = 1763300000;
const ENV = { TRANSLATE_ENGINE: "free", FREE_CHAIN: "gemini:g1", GEMINI_API_KEY: "g", OPENROUTER_API_KEY: "o", CLAUDE_ENABLED: "0",
  REVIEW_CHAIN: "gemini:g1,openrouter:openai/gpt-oss-120b,openrouter:x:free" };

async function put(db, key, source, text, { tier = 1, created = NOW - 7200, copyOf = null, lang = "tr" } = {}) {
  await db.prepare("INSERT INTO translations (key, lang, game, source, text, tier, created, updated, copy_of) VALUES (?, ?, 'gta-6', ?, ?, ?, ?, ?, ?)")
    .bind(key, lang, source, text, tier, created, created, copyOf).run();
}
const row = (db, key, lang = "tr") => db.raw.prepare("SELECT text, tier, updated FROM translations WHERE key = ? AND lang = ?").get(key, lang);

test("ücretsiz gözden geçirme zinciri: ücretli model girmez", () => {
  assert.deepEqual(reviewChain(ENV).map((c) => c.id), ["gemini:g1", "openrouter:x:free"]);
});

test("koruma: yer tutucu, etiket, ad, uzunluk, yazı sistemi, çevrilmemiş", () => {
  assert.equal(reviewGuard("Press ⟦T1⟧ to jump.", "Zıplamak için ⟦T1⟧'e bas.", "Zıplamak için ⟦T1⟧'e bas lan.", "tr"), "");
  assert.equal(reviewGuard("Press ⟦T1⟧ to jump.", "Zıplamak için ⟦T1⟧'e bas.", "Zıplamak için bas.", "tr"), "yer tutucu");
  assert.equal(reviewGuard("Lucia: Get in.", "Lucia: Bin.", "Bin arabaya.", "tr"), "etiket");
  assert.equal(reviewGuard("Welcome to Vice City, Jason.", "Vice City'ye hoş geldin, Jason.", "Şehre hoş geldin, Jason.", "tr"), "ad");
  assert.equal(reviewGuard("Go.", "Git.", "Hemen buradan git, hemen şimdi, durmadan, koşarak git.", "tr"), "uzunluk");
  assert.equal(reviewGuard("We need to get out of here right now.", "Buradan hemen çıkmamız lazım.", "Çık.", "tr"), "uzunluk");
  assert.equal(reviewGuard("Lucia: Shut the fuck up.", "Lucia: Sus.", "Lucia: Kapa çeneni amına koyayım.", "tr"), "");
  assert.equal(reviewGuard("Run now.", "Hemen koş.", "Run now.", "tr"), "çevrilmemiş");
  assert.equal(reviewGuard("Run now.", "اركض الآن.", "Run now please.", "ar"), "yazı");
  assert.equal(reviewGuard("Tourists: Fucking pathetic...", "Turistler: Lan berbat...", "Turistler: Tam bir rezalet...", "tr"), "küfür");
  assert.equal(reviewGuard("Fuck you!", "تبًا لك!", "اذهب بعيدًا!", "ar"), "küfür");
  assert.equal(reviewGuard("OK, Kirk's a freak.", "حسناً، كيرك غريب الأطوار.", "حسناً، Kirk غريب الأطوار.", "ar"), "yazı");
  assert.equal(reviewGuard("Hey, you see that shit!?", "Hey, şu şeyi gördün mü!?", "Hey, şu boku gördün mü!?", "tr"), "");
});

test("ücretsiz gözden geçirme: aynısı ve geçen öneri tier 3, geçmeyen tier 1 kalır, kopyalar da güncellenir, imleç ilerler", async () => {
  const db = makeD1();
  await put(db, "a", "Get in the car.", "Arabaya bin.");
  await put(db, "b", "Lucia: Shut the fuck up.", "Lucia: Sus.");
  await put(db, "c", "Jason: Where's Brian?", "Jason: Brian nerede?");
  await put(db, "d", "Too new.", "Çok yeni.", { created: NOW - 60 });
  await put(db, "e", "Reviewed already.", "Gözden geçti.", { tier: 2 });
  await put(db, "bb", "Lucia: Shut the fuck up.", "Lucia: Sus.", { copyOf: "b" });
  const calls = [];
  const ask = async (_env, lang, lines, _ctx, opts) => {
    calls.push({ lines, opts });
    return { texts: ["Arabaya bin.", "Lucia: Kapa çeneni amına koyayım.", "Brian nerede?"] };
  };
  const result = await freeReview(db, { ...ENV, DB: db }, NOW, { ask });
  assert.deepEqual(calls[0].lines, ["Get in the car. ⟶ Arabaya bin.", "Lucia: Shut the fuck up. ⟶ Lucia: Sus.", "Jason: Where's Brian? ⟶ Jason: Brian nerede?"]);
  assert.equal(calls[0].opts.review, true);
  assert.deepEqual(calls[0].opts.chain.map((c) => c.id), ["gemini:g1", "openrouter:x:free"]);
  assert.deepEqual(result, { reviewed: 2, changed: 1, rejected: 1, chunks: 1, failed: 0 });
  assert.deepEqual([row(db, "a").text, row(db, "a").tier], ["Arabaya bin.", 3]);
  assert.deepEqual([row(db, "b").text, row(db, "b").tier, row(db, "b").updated], ["Lucia: Kapa çeneni amına koyayım.", 3, NOW]);
  assert.deepEqual([row(db, "bb").text, row(db, "bb").tier], ["Lucia: Kapa çeneni amına koyayım.", 3]);
  assert.deepEqual([row(db, "c").text, row(db, "c").tier], ["Jason: Brian nerede?", 1]); // etiket düştü: yazılmaz
  assert.equal(row(db, "d").tier, 1);
  assert.equal(row(db, "e").tier, 2);
  // İkinci tur: imleç geride kalanları (c dahil) yeniden seçmez.
  calls.length = 0;
  const again = await freeReview(db, { ...ENV, DB: db }, NOW + 1800, { ask });
  assert.equal(calls.length, 0);
  assert.equal(again.reviewed, 0);
  // Zamanı dolan d sırayla gelir.
  await freeReview(db, { ...ENV, DB: db }, NOW + 7200, { ask: async (_e, _l, lines) => { calls.push({ lines }); return { texts: ["Çok yeni."] }; } });
  assert.deepEqual(calls.map((c) => c.lines), [["Too new. ⟶ Çok yeni."]]);
  // Sıra bitti: günde bir kez baştan başlar (geride kalan c yeniden sorulur), aynı gün ikinci kez başlamaz.
  calls.length = 0;
  await freeReview(db, { ...ENV, DB: db }, NOW + 9000, { ask });
  assert.equal(calls.length, 0);
  await freeReview(db, { ...ENV, DB: db }, NOW + 86400 + 100, { ask: async (_e, _l, lines) => { calls.push({ lines }); return { texts: lines.map(() => null) }; } });
  assert.deepEqual(calls.map((c) => c.lines), [["Jason: Where's Brian? ⟶ Jason: Brian nerede?"]]);
});

test("ücretsiz gözden geçirme: kapalıyken, Claude açıkken ve servisler doluyken çalışmaz; doluysa imleç ilerlemez", async () => {
  const db = makeD1();
  await put(db, "a", "Get in the car.", "Arabaya bin.");
  const never = async () => { throw new Error("çağrılmamalı"); };
  assert.equal((await freeReview(db, { ...ENV, DB: db, FREE_REVIEW: "0" }, NOW, { ask: never })).stopped, "disabled");
  assert.equal((await freeReview(db, { ...ENV, DB: db, CLAUDE_ENABLED: "1", ANTHROPIC_API_KEY: "k" }, NOW, { ask: never })).stopped, "claude");
  const full = await freeReview(db, { ...ENV, DB: db }, NOW, { ask: async () => ({ texts: null }) });
  assert.equal(full.stopped, "quota");
  let asked = 0;
  await freeReview(db, { ...ENV, DB: db }, NOW, { ask: async (_e, _l, lines) => { asked++; return { texts: lines.map(() => "Arabaya bin.") }; } });
  assert.equal(asked, 1);
  assert.equal(row(db, "a").tier, 3);
  assert.equal(FREE_REVIEW_LIMITS.size, 25);
});
