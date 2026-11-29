// SPDX-License-Identifier: AGPL-3.0-only
// Nino yardımcısı: modelsiz teşhis ağacı (veri: assistant/teshis.json → src/teshis.js).
//
// Sunucu durum tutmaz: her istekte sohbet geçmişinden yeniden kurulur. Nino'nun her mesajı (soru, adım, kapanış) ağacın
// bilinen bir metnidir; onu tanıyıp kullanıcının cevabını okuyarak şunlar çıkarılır:
//   facts  konsol, Nino'nun cihazı (uygulamanın platformundan), ekran, sorun, altyazının nerede göründüğü
//   akış   hangi çözüm yolunda, kaçıncı adımda olunduğu; "oldu" → bitti, "olmadı" → sıradaki olası neden
// Önce eksik bilgi tek soruyla (numaralı seçeneklerle; uygulama isterse `options` düğme olarak gösterir) sorulur, sonra
// en çok koşulu tutan akış adım adım yürür. Ağacın anlamadığı cevapta ya da akış tükenince model devralır; ağacın
// topladığı bilgi ve denenen adımlar modele verilir, çözülemeyen akış panelde "ağaca eklenmeli" diye sayılır.

import { normalize, baseLang } from "./answers-match.js";

const flat = (text) => String(text ?? "").replace(/\s+/g, " ").trim();
const ARABIC = /[؀-ۿ]/;
const TURKISH = /[çğıöşüÇĞİÖŞÜ]/;
const DEVICE_OF_PLATFORM = { mac: "mac", windows: "windows", ios: "iphone", android: "android" };
// Sorunun çözüm yolu için gereken bilgiler (sırayla sorulur).
const NEEDS = {
  kurulum: ["screen"],
  kurulumhata: ["screen"],
  baglanmiyor: ["console"],
  gelmiyor: ["subwhere"],
  kopuyor: [],
  ceviri: [],
  siyahekran: ["screen"],
};
const TV_SCREENS = new Set(["samsung", "lg", "androidtv"]);
// Kurulumda bu ekranlar var olan adım adım zincirlere (hazır cevaplar) devredilir.
const CHAIN_OF_SCREEN = { samsung: "marka-samsung", lg: "marka-lg", androidtv: "marka-android-tv" };

/** Nino mesajının ağaçtaki yeri; başına selam eklenmiş soru da tanınır ("Selam! …\n\nSorun ne?…"). */
function lookup(prepared, text) {
  const whole = prepared.nodes.get(flat(text));
  if (whole) return whole;
  const rest = String(text ?? "").split("\n\n").slice(1).join("\n\n");
  const node = rest ? prepared.nodes.get(flat(rest)) : null;
  return node?.kind === "question" ? node : null;
}

const pick = (texts, lang) => texts?.[lang] ?? texts?.en ?? texts?.tr ?? "";

/** Bir sorunun ekranda görünen hâli: soru + numaralı seçenekler (dil başına tek metin; tanımak için de kullanılır). */
function renderQuestion(question, lang) {
  const lines = question.options.map((o, i) => `${i + 1}. ${pick(o.label, lang)}`);
  return `${pick(question.text, lang)}\n\n${lines.join("\n")}`;
}

function stepText(step, lang, device) {
  return pick(step.variants?.[device], lang) || pick(step.text, lang);
}

/** Ağacı eşlemeye hazırlar: her metnin hangi düğüm olduğu ve seçeneklerin tanıma sözcükleri. */
export function prepareTree(tree, answers = null) {
  const nodes = new Map();
  const langs = ["tr", "ar", "en"];
  const devices = ["mac", "windows", "iphone", "android", ""];
  for (const [qid, question] of Object.entries(tree.questions ?? {})) {
    for (const lang of langs) nodes.set(flat(renderQuestion(question, lang)), { kind: "question", id: qid, lang });
  }
  for (const flow of tree.flows ?? []) {
    flow.steps.forEach((step, index) => {
      for (const lang of langs) {
        for (const device of devices) {
          // Aynı adım metni birden çok akışta olabilir: hepsi aday olarak tutulur.
          const key = flat(stepText(step, lang, device));
          const prev = nodes.get(key);
          const candidate = { flow: flow.id, index };
          if (prev?.kind === "step") { if (!prev.candidates.some((c) => c.flow === flow.id)) prev.candidates.push(candidate); }
          else nodes.set(key, { kind: "step", flow: flow.id, index, lang, candidates: [candidate] });
        }
      }
    });
    for (const lang of langs) {
      if (flow.done) nodes.set(flat(pick(flow.done, lang)), { kind: "done", flow: flow.id, lang });
      if (flow.giveup) nodes.set(flat(pick(flow.giveup, lang)), { kind: "giveup", flow: flow.id, lang });
    }
  }
  for (const [mid, texts] of Object.entries(tree.messages ?? {})) {
    for (const lang of langs) nodes.set(flat(pick(texts, lang)), { kind: "message", id: mid, lang });
  }
  // Seçenek sözcükleri: etiket + match listesi, normalleştirilmiş.
  const lexicon = {};
  for (const [qid, question] of Object.entries(tree.questions ?? {})) {
    const norm = (list) => [...new Set(list.map((p) => normalize(p, "")).filter((p) => p.length >= 2))];
    lexicon[qid] = question.options.map((o) => ({
      id: o.id,
      // Serbest yazıda da aranır (ilk mesaj, ara cümleler).
      phrases: norm([...Object.values(o.label ?? {}), ...Object.values(o.match ?? {}).flat()]),
      // Yalnız bu soruya cevap verilirken ("evet", "başka"): serbest yazıda anlamı belirsiz.
      answerOnly: norm(o.answerOnly ?? []),
    }));
  }
  const yes = new Set(Object.values(tree.yesno?.yes ?? {}).flat().map((w) => normalize(w, "")));
  const no = new Set(Object.values(tree.yesno?.no ?? {}).flat().map((w) => normalize(w, "")));
  const chains = {};
  for (const [screen, id] of Object.entries(CHAIN_OF_SCREEN)) {
    const entry = answers?.entries?.find((e) => e.id === id);
    if (entry) chains[screen] = entry.reply;
  }
  return { tree, nodes, lexicon, yes, no, chains };
}

/** İfade metinde ardışık sözcükler olarak geçiyor mu (sözcük ya da ekli hâli: "ceviri" ~ "cevirileri"; 4 harften kısa
 *  sözcük birebir). Ardışık şartı "uygulamada çeviri var ama TV'ye gelmiyor"u "uygulama gelmiyor" sanmayı önler. */
function phraseIn(phrase, sequences) {
  const parts = phrase.split(" ");
  const same = (p, t) => t === p || (p.length >= 4 && t.startsWith(p));
  return sequences.some((tokens) => tokens.some((_, i) => parts.every((p, j) => tokens[i + j] !== undefined && same(p, tokens[i + j]))));
}

/** Metinde geçen seçenek; en uzun eşleşen ifade kazanır. `answer`: bu soruya verilmiş cevap (answerOnly da sayılır). */
function findOption(prepared, qid, text, answer = false) {
  const sequences = [normalize(text, "").split(" ").filter(Boolean), normalize(text, " ").split(" ").filter(Boolean)];
  let best = null;
  for (const option of prepared.lexicon[qid] ?? []) {
    for (const phrase of answer ? [...option.phrases, ...option.answerOnly] : option.phrases) {
      if (phraseIn(phrase, sequences) && (!best || phrase.length > best.length)) best = { id: option.id, length: phrase.length };
    }
  }
  return best?.id ?? null;
}

/** Bir soruya verilen cevap: numara ("2") ya da seçeneğin adı. */
function parseAnswer(prepared, qid, text) {
  const options = prepared.tree.questions[qid]?.options ?? [];
  const digits = normalize(text).replace(/[٠-٩]/g, (d) => String("٠١٢٣٤٥٦٧٨٩".indexOf(d)));
  const number = /^\s*(\d{1,2})\s*\.?\s*$/.exec(digits);
  if (number) return options[Number(number[1]) - 1]?.id ?? null;
  return findOption(prepared, qid, text, true);
}

function parseYesNo(prepared, text) {
  const words = normalize(text, "").split(" ").filter(Boolean);
  if (!words.length || words.length > 6) return null;
  const hay = ` ${words.join(" ")} `;
  // Tam ifade, sözcük sınırıyla. Olumsuz önce: Arapça "ما زبط" içinde "زبط" (oldu) geçer; "evet ama olmadı" olumsuzdur.
  const has = (set) => [...set].some((phrase) => phrase && hay.includes(` ${phrase} `));
  if (has(prepared.no)) return "no";
  return has(prepared.yes) ? "yes" : null;
}

/** Ağacın dili: Arapça yazı → ar; Türkçe uygulama ya da Türkçe harf → tr; İngilizce uygulama → en; yoksa ağaç devre dışı. */
function treeLang(input) {
  const text = input.messages[input.messages.length - 1]?.text ?? "";
  const app = baseLang(input.language);
  if (ARABIC.test(text)) return app === "ur" ? null : "ar";
  if (app === "ar") return "ar";
  if (app === "tr" || TURKISH.test(text)) return "tr";
  if (app === "en" || !app) return "en";
  return null;
}

function bestFlow(tree, facts) {
  let best = null;
  for (const flow of tree.flows ?? []) {
    const keys = Object.entries(flow.when ?? {});
    if (!keys.every(([k, v]) => facts[k] === v)) continue;
    if (!best || keys.length > Object.keys(best.when ?? {}).length) best = flow;
  }
  return best;
}

/** Sohbet geçmişinden bilinenler ve ağaçtaki yer. */
export function readState(prepared, input) {
  const facts = {};
  const device = DEVICE_OF_PLATFORM[input.platform];
  if (device) facts.device = device;
  const tried = [];
  let node = null;
  let solved = false;
  let unparsed = false;
  let active = false;
  let steps = { candidates: [] };
  for (const message of input.messages) {
    if (message.role === "assistant") {
      node = lookup(prepared, message.text);
      if (node) active = true;
      solved = false;
      if (node?.kind === "step") steps = { candidates: node.candidates };
      continue;
    }
    const text = message.text ?? "";
    unparsed = false;
    // Serbest yazıdaki bilgiler (ör. "iPhone'um var, Samsung TV'de çeviri yok").
    // Yalnız henüz bilinmeyenleri doldurur; soruya verilen açık cevap ise her zaman yazar.
    for (const qid of Object.keys(prepared.tree.questions ?? {})) {
      if (qid in facts) continue;
      const found = findOption(prepared, qid, text);
      if (found) facts[qid] = found;
    }
    // Altyazının nerede göründüğü biliniyorsa sorun "altyazı gelmiyor"dur.
    if (!facts.problem && facts.subwhere) facts.problem = "gelmiyor";
    if (node?.kind === "question") {
      const answer = parseAnswer(prepared, node.id, text);
      if (answer) facts[node.id] = answer;
      else unparsed = true;
    } else if (node?.kind === "step") {
      const yn = parseYesNo(prepared, text);
      const flow = prepared.tree.flows.find((f) => f.id === node.flow);
      if (yn === "yes") solved = true;
      else if (yn === "no") tried.push(flow?.steps[node.index]?.id ?? String(node.index));
      else unparsed = true;
    } else if (node?.kind === "giveup" || node?.kind === "message" || node?.kind === "done") {
      unparsed = true; // kapanıştan sonra serbest yazı: model devralır
    }
  }
  // Son Nino mesajı ağacın değilse (ör. hazır cevap zinciri ya da model) ağaç karışmaz.
  const lastAssistant = [...input.messages].reverse().find((m) => m.role === "assistant");
  const inTree = Boolean(lastAssistant && lookup(prepared, lastAssistant.text));
  return { facts, tried, node, solved, unparsed, active, inTree, steps };
}

const question = (prepared, qid, lang, prefix = "") => {
  const q = prepared.tree.questions[qid];
  return {
    reply: `${prefix}${renderQuestion(q, lang)}`,
    options: q.options.map((o) => pick(o.label, lang)),
    node: `q:${qid}`,
  };
};

/**
 * Ağacın cevabı. Döner: null (ağaç bu sohbete karışmaz) | { reply, options?, node } | { handoff: true, ... }.
 * Ağaç ilk mesajda yalnız bir sorun anlatılıyorsa (ya da `greeting` verilmişse: selamlaşma) başlar; sonra yalnız son
 * Nino mesajı ağacın bir düğümüyse sürer.
 */
export function diagnose(prepared, input, { greeting = null } = {}) {
  const lang = treeLang(input);
  if (!lang) return null;
  const state = readState(prepared, input);
  const { facts } = state;
  const first = input.messages.length === 1;
  if (!state.inTree) {
    if (first && greeting !== null) return question(prepared, "problem", lang, greeting);
    if (!(first && facts.problem)) return null;
  }
  const result = (extra) => ({ facts, tried: state.tried, lang, ...extra });
  if (state.unparsed) {
    const current = bestFlow(prepared.tree, facts);
    // Aynı metin birden çok akışta olabilir: bilinenlere en uyan akış sayılır.
    const flowId = state.node?.kind === "step"
      ? state.steps.candidates.find((c) => c.flow === current?.id)?.flow ?? state.node.flow
      : state.node?.flow ? current?.id ?? state.node.flow : undefined;
    return result({ handoff: true, reason: "left", at: flowId ?? state.node?.id ?? "" });
  }
  if (state.solved) {
    const current = bestFlow(prepared.tree, facts);
    const id = state.steps.candidates.find((c) => c.flow === current?.id)?.flow ?? state.steps.candidates[0]?.flow;
    const flow = prepared.tree.flows.find((f) => f.id === id);
    return result({ reply: pick(flow?.done, lang), node: `done:${flow?.id}`, solved: flow?.id });
  }
  if (!facts.problem) return result(question(prepared, "problem", lang));
  if (facts.problem === "diger") return result({ reply: pick(prepared.tree.messages.otherProblem, lang), node: "m:otherProblem" });
  for (const need of NEEDS[facts.problem] ?? []) if (!facts[need]) return result(question(prepared, need, lang));
  if (facts.problem === "gelmiyor" && facts.subwhere === "device" && !facts.screen) return result(question(prepared, "screen", lang));
  if (facts.console === "ps4") return result({ reply: pick(prepared.tree.messages.ps4, lang), node: "m:ps4" });
  if (facts.screen === "other" && facts.problem !== "baglanmiyor" && facts.problem !== "ceviri") {
    return result({ reply: pick(prepared.tree.messages.otherScreen, lang), node: "m:otherScreen" });
  }
  // Kurulum: TV türüne göre var olan adım adım zincirin ilk adımı (sonrası hazır cevaplarla sürer).
  if (facts.problem === "kurulum" && TV_SCREENS.has(facts.screen) && prepared.chains[facts.screen]) {
    return result({ reply: pick(prepared.chains[facts.screen], lang), node: `chain:${facts.screen}` });
  }
  const flow = bestFlow(prepared.tree, facts);
  if (!flow) return result({ handoff: true, reason: "noflow", at: facts.problem });
  const at = state.steps.candidates.find((c) => c.flow === flow.id);
  const next = at ? at.index + 1 : 0;
  if (next >= flow.steps.length) return result({ reply: pick(flow.giveup, lang), node: `giveup:${flow.id}`, unsolved: flow.id });
  return result({ reply: stepText(flow.steps[next], lang, facts.device ?? ""), node: `step:${flow.id}:${next}` });
}

const LABELS = { problem: "problem", subwhere: "subtitles visible on the phone/computer", screen: "screen", console: "console", device: "device running Nino" };

/** Modelin bilmesi gerekenler (ağacın topladığı bilgi ve denenmiş adımlar), sistem metnine eklenir. */
export function factsForModel(prepared, state) {
  const facts = state?.facts ?? {};
  const parts = Object.entries(facts).map(([k, v]) => `${LABELS[k] ?? k}: ${v}`);
  if (!parts.length && !state?.tried?.length) return "";
  const tried = state.tried?.length ? `\nSteps the user already tried WITHOUT success (do not repeat them): ${state.tried.join(", ")}.` : "";
  return `KNOWN SETUP (collected by Nino's guided questions; don't ask these again): ${parts.join("; ")}.${tried}`;
}
