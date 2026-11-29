// SPDX-License-Identifier: AGPL-3.0-only
// Teşhis ağacı motoru (src/diagnosis.js): küçük bir deneme ağacıyla. Gerçek ağacın içerik denetimi assistant-answers.test.js'te.
import { test } from "node:test";
import assert from "node:assert/strict";
import { prepareTree, diagnose, readState, factsForModel } from "../src/diagnosis.js";

const L = (tr, ar = `ع ${tr}`, en = `en ${tr}`) => ({ tr, ar, en });
const TREE = {
  yesno: { yes: { tr: ["evet", "oldu", "düzeldi"], ar: ["ايه", "زبط"], en: ["yes"] }, no: { tr: ["hayır", "olmadı", "hala"], ar: ["لا", "ما زبط"], en: ["no"] } },
  questions: {
    problem: { text: L("Sorun ne?"), options: [
      { id: "kurulum", label: L("Kurulum"), match: { tr: ["kurmak istiyorum"] } },
      { id: "gelmiyor", label: L("Altyazı gelmiyor"), match: { tr: ["tvde yok", "gelmiyor"], ar: ["الترجمة ما تطلع"] } },
      { id: "baglanmiyor", label: L("Bağlanmıyor"), match: { tr: ["baglanmiyor", "baglaniyorda"] } },
      { id: "diger", label: L("Başka bir şey"), match: {} },
    ] },
    subwhere: { text: L("Telefonda görünüyor mu?"), options: [
      { id: "device", label: L("Evet, telefonda var"), match: { tr: ["telefonda var"] } },
      { id: "none", label: L("Hiçbir yerde yok"), match: { tr: ["hicbir yerde"] } },
    ] },
    screen: { text: L("Ekranın ne?"), options: [
      { id: "samsung", label: L("Samsung TV"), match: { "*": ["samsung"] } },
      { id: "lg", label: L("LG TV"), match: { "*": ["lg"] } },
      { id: "androidtv", label: L("Android TV"), match: { "*": ["tcl", "sony"] } },
      { id: "other", label: L("Başka TV"), match: {} },
    ] },
    console: { text: L("Konsolun ne?"), options: [
      { id: "ps5", label: L("PS5"), match: {} }, { id: "xbox", label: L("Xbox"), match: {} }, { id: "ps4", label: L("PS4"), match: {} },
    ] },
  },
  flows: [
    { id: "tv-gelmiyor", when: { problem: "gelmiyor", subwhere: "device" }, steps: [
      { id: "wifi", text: L("Aynı Wi-Fi mı? Oldu mu?") },
      { id: "acik", text: L("TV'de Nino açık mı? Oldu mu?"), variants: { iphone: L("iPhone: TV'de Nino açık mı? Oldu mu?") } },
    ], done: L("Süper!"), giveup: L("Üzgünüm, ne görüyorsun?") },
    { id: "tv-gelmiyor-lg", when: { problem: "gelmiyor", subwhere: "device", screen: "lg" }, steps: [
      { id: "lg-sure", text: L("LG süresi doldu mu? Oldu mu?") },
    ], done: L("Süper LG!"), giveup: L("LG üzgünüm") },
    { id: "ps5", when: { problem: "baglanmiyor", console: "ps5" }, steps: [{ id: "ps5-wifi", text: L("PS5 aynı ağda mı? Oldu mu?") }], done: L("Bağlandı!"), giveup: L("PS5 üzgünüm") },
  ],
  messages: { ps4: L("PS4 desteklenmiyor."), otherScreen: L("Bu TV olmaz."), otherProblem: L("Ne olduğunu bir cümleyle yaz.") },
};
const ANSWERS = { entries: [{ id: "marka-samsung", reply: L("Samsung 1. adım") }] };
const P = prepareTree(TREE, ANSWERS);
const u = (text) => ({ role: "user", text, images: [] });
const b = (text) => ({ role: "assistant", text, images: [] });
const run = (messages, platform = "ios", language = "tr") => diagnose(P, { messages, platform, language });

/** Bir konuşmayı yürütür: her kullanıcı mesajına ağacın cevabı eklenir. */
function talk(lines, platform = "ios", language = "tr") {
  const messages = [];
  const out = [];
  for (const line of lines) {
    messages.push(u(line));
    const r = run(messages, platform, language);
    out.push(r);
    if (r?.reply) messages.push(b(r.reply));
  }
  return out;
}

test("serbest ilk mesajdan bilgi çıkar, eksik olanı tek soruyla sorar", () => {
  const r = run([u("çeviri tvde yok")]);
  assert.match(r.reply, /^Telefonda görünüyor mu\?\n\n1\. Evet, telefonda var\n2\. Hiçbir yerde yok$/);
  assert.deepEqual(r.options, ["Evet, telefonda var", "Hiçbir yerde yok"]);
  // Sorun anlatmayan ilk mesaja karışmaz (ör. "ücretsiz mi"); selamlaşmada sorunu sorar.
  assert.equal(run([u("ücretsiz mi")]), null);
  const hi = diagnose(P, { messages: [u("merhaba")], platform: "ios", language: "tr" }, { greeting: "Selam!\n\n" });
  assert.match(hi.reply, /^Selam!\n\nSorun ne\?/);
  // Selamlı sorunun cevabı da okunur.
  assert.match(run([u("merhaba"), b(hi.reply), u("2")]).reply, /Telefonda görünüyor mu/);
});

test("numara ya da ad ile cevap; akış adım adım, olmadı → sıradaki, oldu → bitti", () => {
  const [q1, q2, s1, s2, done] = talk(["altyazı gelmiyor", "1", "samsung", "olmadı", "oldu"]);
  assert.match(q1.reply, /Telefonda görünüyor mu/);
  assert.match(q2.reply, /Ekranın ne/);
  assert.equal(s1.reply, "Aynı Wi-Fi mı? Oldu mu?");
  assert.equal(s2.reply, "iPhone: TV'de Nino açık mı? Oldu mu?"); // cihaza göre adım
  assert.equal(done.reply, "Süper!");
  assert.equal(done.solved, "tv-gelmiyor");
});

test("en çok koşulu tutan akış seçilir; akış tükenince özür + çözülemedi işareti", () => {
  const [, , s1, giveup] = talk(["altyazı gelmiyor", "telefonda var", "LG", "hala"]);
  assert.equal(s1.reply, "LG süresi doldu mu? Oldu mu?");
  assert.equal(giveup.reply, "LG üzgünüm");
  assert.equal(giveup.unsolved, "tv-gelmiyor-lg");
});

test("aynı bilgi tekrar sorulmaz; ilk mesajdaki marka ve sorun hatırlanır", () => {
  const [q, s1] = talk(["samsung tvde çeviri gelmiyor", "telefonda var"]);
  assert.match(q.reply, /Telefonda görünüyor mu/);
  assert.equal(s1.reply, "Aynı Wi-Fi mı? Oldu mu?"); // ekran sorulmadı: samsung biliniyordu
});

test("anlaşılmayan cevapta model devralır; topladığı bilgi ve denenen adımlar modele gider", () => {
  const [, , , s2] = talk(["altyazı gelmiyor", "1", "samsung", "olmadı"]);
  assert.ok(s2.reply);
  const messages = [u("altyazı gelmiyor"), b(run([u("altyazı gelmiyor")]).reply), u("1")];
  messages.push(b(run(messages).reply), u("samsung"));
  messages.push(b(run(messages).reply), u("olmadı"));
  messages.push(b(run(messages).reply), u("TV ekranı mavi oldu ve bir uyarı çıktı"));
  const h = run(messages);
  assert.equal(h.handoff, true);
  assert.deepEqual(h.tried, ["wifi"]);
  const known = factsForModel(P, h);
  assert.match(known, /problem: gelmiyor; .*screen: samsung/);
  assert.match(known, /device running Nino: iphone/);
  assert.match(known, /already tried WITHOUT success.*wifi/);
});

test("kurulum + Samsung: var olan adım adım zincire devreder; PS4 ve desteklenmeyen TV mesajı", () => {
  const [q, chain] = talk(["kurmak istiyorum", "1"]);
  assert.match(q.reply, /Ekranın ne/);
  assert.equal(chain.reply, "Samsung 1. adım");
  // Zincir başlayınca ağaç karışmaz (son Nino mesajı ağacın değil).
  assert.equal(run([u("kurmak istiyorum"), b(q.reply), u("1"), b(chain.reply), u("tamam")]), null);
  const [, ps4] = talk(["konsola bağlanmıyor", "3"]);
  assert.equal(ps4.reply, "PS4 desteklenmiyor.");
  const [, , other] = talk(["altyazı gelmiyor", "1", "4"]);
  assert.equal(other.reply, "Bu TV olmaz.");
});

test("Arapça konuşma Arapça sürer; cihaz uygulamanın platformundan gelir", () => {
  const [q] = talk(["الترجمة ما تطلع"], "android", "tr");
  assert.match(q.reply, /^ع Telefonda/);
  const s = readState(P, { messages: [u("x")], platform: "windows", language: "tr" });
  assert.equal(s.facts.device, "windows");
});

// ---- Gerçek ağaç (assistant/teshis.json) ----
import { TREE as REAL } from "../src/teshis.js";
import { ANSWERS as REAL_ANSWERS } from "../src/answers.js";
import { makeD1 } from "./d1-shim.js";
import { handle } from "../src/worker.js";
import { assistantStats } from "../src/assistant.js";
import { randomUUID } from "node:crypto";

const R = prepareTree(REAL, REAL_ANSWERS);
const questionsOutside = (t) => (t.replace(/["“«][^"”»]*["”»]/g, "").match(/[?؟]/g) ?? []).length;

test("gerçek ağaç: her metin tr/ar/en, sade biçim, adımlar tek kontrol sorusuyla biter", () => {
  const all = [];
  for (const q of Object.values(REAL.questions)) { all.push(q.text); for (const o of q.options) all.push(o.label); }
  for (const f of REAL.flows) {
    for (const s of f.steps) { all.push(s.text); for (const v of Object.values(s.variants ?? {})) all.push(v); }
    all.push(f.done, f.giveup);
  }
  for (const m of Object.values(REAL.messages)) all.push(m);
  for (const L of all) {
    for (const lang of ["tr", "ar", "en"]) {
      assert.ok(L[lang]?.trim(), `eksik ${lang}: ${JSON.stringify(L).slice(0, 80)}`);
      assert.ok(questionsOutside(L[lang]) <= 1, `birden çok soru: ${L[lang].slice(0, 80)}`);
      assert.doesNotMatch(L[lang], /\*\*|\[[^\]]+\]\(/);
    }
    assert.doesNotMatch(L.ar, /[ğışĞİŞ]/, "Arapça metinde Türkçe harf");
  }
  for (const f of REAL.flows) for (const s of f.steps) for (const lang of ["tr", "ar"]) {
    assert.equal(questionsOutside(s.text[lang]), 1, `${f.id}/${s.id} [${lang}] kontrol sorusuyla bitmeli`);
  }
});

test("gerçek ağaç: en sık 20 sorunun her biri bir akışa ya da zincire varır", () => {
  // [ilk mesaj, platform, beklenen akış/zincir öneki] — canlıdaki raporların en sık konularından (genelleştirilmiş).
  const cases = [
    ["çeviri telefonda var ama tvde görünmüyor", "ios", ["samsung"], "step:gelmiyor-tv-samsung"],
    ["samsung tv kurulum hatası", "mac", [], "step:kurulumhata-samsung"],
    ["ps5 bağlanıyorda kalıyor", "android", [], "step:baglanmiyor-ps5"],
    ["lg tvye kurulum hata veriyor", "windows", [], "step:kurulumhata-lg"],
    ["tv bağlanmayı bekliyor diyor", "android", ["1", "3"], "step:gelmiyor-tv-androidtv"],
    ["android tvye kurulmuyor", "mac", [], "step:kurulumhata-androidtv"],
    ["oyun oynarken bağlantı kopuyor", "ios", [], "step:kopuyor"],
    ["eşleşme hatası alıyorum", "android", ["1"], "step:baglanmiyor-ps5"],
    ["xbox bağlanmıyor", "windows", [], "step:baglanmiyor-xbox"],
    ["altyazı hiç gelmiyor", "android", ["2"], "step:gelmiyor-hic"],
    ["tv siyah ekran oldu", "android", ["2"], "step:siyahekran-lg"],
    ["çeviriler saçma", "ios", [], "step:ceviri"],
    ["TV uygulamasını nasıl kurarım", "android", ["1"], "chain:samsung"],
    ["الترجمة ما تطلع على التلفزيون", "ios", ["1", "3"], "step:gelmiyor-tv-androidtv"],
    ["البلايستيشن ما يتصل", "android", ["1"], "step:baglanmiyor-ps5"],
  ];
  for (const [first, platform, answers, expected] of cases) {
    const messages = [u(first)];
    let r = diagnose(R, { messages, platform, language: "tr" });
    for (const a of answers) {
      assert.ok(r?.reply, `${first}: cevap yok (${JSON.stringify(r)})`);
      messages.push(b(r.reply), u(a));
      r = diagnose(R, { messages, platform, language: "tr" });
    }
    assert.ok(r?.node?.startsWith(expected), `${first} → ${r?.node} (beklenen ${expected})`);
  }
});

test("sunucu: ağacın sorusu seçeneklerle döner, çözülemeyen akış panelde 'ağaca eklenmeli'", async () => {
  const env = { DB: makeD1(), EXPORT_TOKEN: "t", INSTALL_SALT: "s", ASSISTANT_PROVIDER: "openrouter", OPENROUTER_API_KEY: "o", ASSISTANT_FALLBACK: "0" };
  const calls = [];
  const fake = async (_e, system) => { calls.push(system); return { reply: "model", report: null, cost: 1000 }; };
  const install = randomUUID();
  const post = async (messages) => (await handle(new Request("http://pool/v1/assistant", { method: "POST",
    body: JSON.stringify({ v: 1, install, app: "4.5.0", platform: "ios", language: "tr", messages }) }), env, 1763300000, fake)).json();
  const history = [{ role: "user", text: "altyazı gelmiyor" }];
  let body = await post(history);
  assert.equal(body.options.length, 2);
  // Seçenek → ekran sorusu → akış; her adımda "olmadı" → sonunda özür ve çözülemedi.
  for (const answer of ["1", "1"]) { history.push({ role: "assistant", text: body.reply }, { role: "user", text: answer }); body = await post(history); }
  const flow = REAL.flows.find((f) => f.id === "gelmiyor-tv-samsung");
  for (let i = 0; i < flow.steps.length; i++) {
    history.push({ role: "assistant", text: body.reply }, { role: "user", text: "olmadı" });
    body = await post(history);
  }
  assert.equal(body.reply, flow.giveup.tr);
  // Özürden sonra serbest anlatım: model, toplanan bilgiyle.
  history.push({ role: "assistant", text: body.reply }, { role: "user", text: "TV'de Nino açık ama ekranda bir uyarı var" });
  body = await post(history);
  assert.equal(body.reply, "model");
  assert.match(calls[0], /KNOWN SETUP.*screen: samsung/);
  assert.match(calls[0], /already tried WITHOUT success/);
  const stats = await assistantStats(env.DB, env, 1763300000);
  assert.ok(stats.tree >= flow.steps.length + 3);
  assert.deepEqual(stats.treeTodo.map((t) => t.id).sort(), ["left:gelmiyor-tv-samsung", "unsolved:gelmiyor-tv-samsung"].sort());
});
