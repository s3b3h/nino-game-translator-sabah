// SPDX-License-Identifier: AGPL-3.0-only
// Japonca hedef dil: hiçbir uç nokta reddetmez ya da Türkçeye düşürmez; talimat, ücretsiz motorlar, gözden geçirme
// korumaları ve yardımcının dil tanıması Japoncayı bilir.
import { test } from "node:test";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { makeD1 } from "./d1-shim.js";
import { handle } from "../src/worker.js";
import { LANGUAGES, instructions, compactInstructions } from "../src/translate.js";
import { askFree } from "../src/free.js";
import { reviewGuard } from "../src/freereview.js";
import { ANSWERS } from "../src/answers.js";
import { prepareLibrary, matchAnswer, scriptLang } from "../src/answers-match.js";

const NOW = 1763300000;
const TOKEN = "deneme-anahtari";
const json = (status, body) => new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });

function setup(vars = {}) {
  const env = { DB: makeD1(), INSTALL_SALT: "tuz", ANTHROPIC_API_KEY: "k", TRANSLATE_LANGS: "tr,ja", EXPORT_TOKEN: TOKEN, ...vars };
  const calls = [];
  const fake = async (_env, lang, lines) => { calls.push({ lang, lines }); return { texts: lines.map((l) => `JA:${l}`), cost: 1000 }; };
  const post = (body) => handle(new Request("http://pool/v1/translate", { method: "POST", body: JSON.stringify(body) }), env, NOW, undefined, fake);
  const get = (path) => handle(new Request(`http://pool${path}`, { headers: { authorization: `Bearer ${TOKEN}` } }), env, NOW);
  const admin = (path) => handle(new Request(`http://pool${path}`, { method: "POST", headers: { authorization: `Bearer ${TOKEN}` } }), env, NOW);
  return { env, post, get, admin, calls };
}
const req = (lines, lang) => ({ v: 1, install: randomUUID(), app: "4.7.0", platform: "mac", lang, game: "gta-vi", lines });

test("Japonca: dil listesinde, ja ve ja-JP ile /v1/translate çevirir (Türkçeye düşmez)", async () => {
  assert.equal(LANGUAGES.ja, "Japanese");
  for (const lang of ["ja", "ja-JP", "JA_jp"]) {
    const { post, calls } = setup();
    const res = await post(req(["Get in the car!"], lang));
    assert.equal(res.status, 200, lang);
    const body = await res.json();
    assert.deepEqual(body.translations, [{ text: "JA:Get in the car!", tier: 1 }]);
    assert.equal(calls[0].lang, "ja");
  }
});

test("Japonca: havuz çevirileri ve paketler ja ile listelenir; çeviri Türkçe havuza yazılmaz", async () => {
  const { post, get } = setup();
  await post(req(["Where are you going?"], "ja"));
  const list = await (await get("/v1/translations?lang=ja-JP")).json();
  assert.equal(list.ok, true);
  assert.deepEqual(list.items.map((i) => i[1]), ["JA:Where are you going?"]);
  const tr = await (await get("/v1/translations?lang=tr")).json();
  assert.deepEqual(tr.items, []);
  const packs = await get("/v1/packs?lang=ja");
  assert.equal(packs.status, 200);
  assert.deepEqual((await packs.json()).packs, []);
});

test("Japonca: TRANSLATE_LANGS'ta yoksa satır havuza yazılır, model çağrılmaz (Arapça gibi)", async () => {
  const { post, calls } = setup({ TRANSLATE_LANGS: "tr" });
  const body = await (await post(req(["Hold on."], "ja"))).json();
  assert.equal(body.limited, "lang");
  assert.equal(body.translations[0].text, null);
  assert.equal(calls.length, 0);
});

test("Japonca: toplu çeviri ve gözden geçirme uç noktaları ja'yı Türkçeye çevirmez; bilinmeyen dil 400", async () => {
  const { admin } = setup();
  for (const path of ["/v1/batch-run", "/v1/review-run"]) {
    const res = await admin(`${path}?lang=ja`);
    assert.equal(res.status, 200, path);
    assert.equal((await res.json()).lang, "ja");
    assert.equal((await (await admin(path)).json()).lang, "tr");
    assert.equal((await admin(`${path}?lang=xx`)).status, 400);
  }
});

test("Japonca talimat: kibar です/ます, adlar Latin harfle, 、。！？, ⟦T1⟧ aynen; kısa talimatta da", () => {
  for (const text of [instructions("ja"), compactInstructions("ja")]) {
    assert.match(text, /Japanese/);
    assert.match(text, /です\/ます/);
    assert.match(text, /Latin letters/);
    assert.match(text, /、。！？/);
    assert.match(text, /⟦T1⟧/);
  }
  assert.doesNotMatch(instructions("tr"), /です/);
  assert.doesNotMatch(compactInstructions("ar"), /です/);
});

test("Japonca ücretsiz motorlar: DeepL JA + kibar hitap, Workers AI m2m100 japanese", async () => {
  const env = { FREE_CHAIN: "deepl:free", DEEPL_API_KEY: "abc:fx", DB: makeD1() };
  let sent = null;
  const fetcher = async (_url, init) => { sent = JSON.parse(init.body); return json(200, { translations: sent.text.map(() => ({ text: "待って！" })) }); };
  const answer = await askFree(env, "ja", ["Wait!"], [], { now: NOW, fetcher });
  assert.deepEqual(answer.texts, ["待って！"]);
  assert.equal(sent.target_lang, "JA");
  assert.equal(sent.formality, "prefer_more");
  await askFree(env, "tr", ["Wait!"], [], { now: NOW + 1, fetcher });
  assert.equal(sent.formality, "prefer_less");

  const runs = [];
  const AI = { async run(model, input) { runs.push(input); return { translated_text: "ボートのそばにいて。" }; } };
  const ai = await askFree({ FREE_CHAIN: "workersai:@cf/meta/m2m100-1.2b", AI, DB: makeD1() }, "ja", ["Stay close to the boat."], [], { now: NOW + 2 });
  assert.deepEqual(ai.texts, ["ボートのそばにいて。"]);
  assert.equal(runs[0].target_lang, "japanese");
});

test("Japonca gözden geçirme korumaları: kısa Japonca geçer; yazı, yer tutucu ve küfür korunur", () => {
  const source = "Where the fuck do you think you're going, motherfucker?";
  // Japonca İngilizceden çok kısadır: uzunluk sınırına takılmaz.
  assert.equal(reviewGuard(source, "どこ行くんだよ、クソ野郎？", "どこへ行くつもりだ、クソ野郎！", "ja"), "");
  assert.equal(reviewGuard("Where are you going?", "どこ行くの？", "どこへ？", "ja"), "");
  assert.equal(reviewGuard(source, "どこ行くんだよ、クソ野郎？", "Where are you going, man?", "ja"), "yazı");
  assert.equal(reviewGuard(source, "どこ行くんだよ、クソ野郎？", "どこへ行くんですか？", "ja"), "küfür");
  assert.equal(reviewGuard("Press ⟦T1⟧ to jump.", "⟦T1⟧でジャンプ。", "ジャンプしてください。", "ja"), "yer tutucu");
  assert.equal(reviewGuard("Lucia: Get in.", "Lucia: 乗って。", "乗ってください。", "ja"), "etiket");
});

test("yardımcı: Japonca yazı tanınır, son çare cevabı Japonca; hazır cevap İngilizceye düşer, Türkçeye asla", () => {
  assert.equal(scriptLang("テレビに字幕が出ません", "ja"), "ja");
  assert.equal(scriptLang("字幕", "ja"), "ja");
  assert.equal(scriptLang("字幕", "en"), null);
  assert.equal(scriptLang("PS5 TV", "ja"), null);
  assert.match(ANSWERS.busy.ja, /開発者/);

  const library = prepareLibrary(ANSWERS);
  const ask = (text) => matchAnswer(library, { language: "ja-JP", platform: "android", messages: [{ role: "user", text, images: [] }] });
  // Japonca uygulama, İngilizce soru: İngilizce hazır cevap.
  const english = ask("which languages");
  assert.equal(english?.lang, "en");
  assert.match(english.reply, /12 languages/);
  assert.match(english.reply, /Japanese/);
  // "PS5 TV" Türkçe ve İngilizce tetikleyicide eşit: Japonca uygulamaya İngilizcesi (eskiden Türkçesi gidiyordu).
  const setup = ask("PS5 TV");
  assert.equal(setup?.lang, "en");
  assert.equal(setup.direct, true);
  assert.match(setup.reply, /easiest setup/);
  // Japonca yazılmış mesaj Latin tetikleyiciye uysa da hazır cevap doğrudan verilmez, modele İngilizce ipucu olur.
  const mixed = ask("PS5 TV スマホ");
  assert.equal(mixed?.lang, "ja");
  assert.equal(mixed.direct, false);
  // Japonca yazılmış her soru: Türkçe hazır cevap verilmez (eşleşmezse model Japonca yazar).
  for (const text of ["対応している言語は？", "PS5 TV スマホ", "Samsungのテレビ"]) {
    const m = ask(text);
    if (m) {
      assert.notEqual(m.lang, "tr", text);
      if (m.direct) assert.doesNotMatch(m.reply, /[ğışİŞ]/, text);
    }
  }
});

test("hazır cevap: dil listesi 12 dil ve Japonca", () => {
  const entry = ANSWERS.entries.find((e) => e.id === "diller");
  assert.match(entry.reply.tr, /12 dile/);
  assert.match(entry.reply.tr, /Japonca/);
  assert.match(entry.reply.ja, /12の言語/);
  for (const [lang, text] of Object.entries(entry.reply)) assert.doesNotMatch(text, /\b11\b|১১/, lang);
});

test("yardımcı: uygulama dili gelmezse eşit güçte eski sıra (ilk tetikleyici) korunur", () => {
  const library = prepareLibrary(ANSWERS);
  const m = matchAnswer(library, { language: "", platform: "android", messages: [{ role: "user", text: "PS5 TV", images: [] }] });
  assert.equal(m?.lang, "tr");
});

test("küfür koruması: カスタム (özel) küfür sayılmaz", () => {
  assert.equal(reviewGuard("Custom outfit", "カスタム衣装", "カスタムの衣装", "ja"), "");
});

test("/v1/assistant: Japonca soru modele Japonca uygulama diliyle gider; sınır dolunca Japonca son çare cevabı", async () => {
  const env = { DB: makeD1(), EXPORT_TOKEN: TOKEN, INSTALL_SALT: "tuz", ASSISTANT_PROVIDER: "gemini", GEMINI_API_KEY: "k",
    ASSISTANT_FALLBACK: "openrouter", OPENROUTER_API_KEY: "o", ASSISTANT_FALLBACK_MODEL: "google/gemini-2.5-flash-lite",
    ASSISTANT_DAILY_USD: "0.004", ASSISTANT_FALLBACK_DAILY_USD: "0.001" };
  const calls = [];
  const fake = async (_env, system, _messages, target) => { calls.push({ system, target: target.role }); return { reply: "テレビアプリを開いてください。", report: null, cost: 5000 }; };
  const post = (text) => handle(new Request("http://pool/v1/assistant", { method: "POST", body: JSON.stringify({
    v: 1, install: randomUUID(), app: "4.7.0", platform: "android", language: "ja", messages: [{ role: "user", text }] }) }), env, NOW, fake);
  const first = await (await post("テレビに字幕が出ません")).json();
  assert.equal(first.reply, "テレビアプリを開いてください。");
  assert.match(calls[0].system, /App language: ja/);
  // Ana ve yedek modelin günlük sınırı dolar: model çağrılmaz, Japonca "ilettim" cevabı.
  await post("もう一度質問します");
  const busy = await (await post("三つ目の質問です")).json();
  assert.equal(busy.reply, ANSWERS.busy.ja);
  assert.equal(calls.length, 2);
});

import { packId } from "../src/packs.js";
test("packId önekini iki kez eklemez", () => {
  assert.equal(packId("pool-pool-grand-theft-auto-vi"), "pool-grand-theft-auto-vi");
  assert.equal(packId("grand-theft-auto-vi"), "pool-grand-theft-auto-vi");
});
