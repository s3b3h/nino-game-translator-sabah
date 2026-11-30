// SPDX-License-Identifier: AGPL-3.0-only
// Sitedeki "Nino'ya Sor" sohbet penceresi. Uygulamalardaki yardımcıyla aynı sunucuya (POST /v1/assistant, platform "web")
// sorar. Metinler sayfadaki #nino-chat öğesinin data-* özniteliklerinden gelir (sayfanın dili). Sohbet yalnız bu sekmede
// (sessionStorage) tutulur; sunucu web ziyaretçisini IP özetiyle sınırlar, kurulum sayısına katmaz.
// Google Analytics: yalnız ziyaretçi "Kabul et" derse yüklenir; seçim bu tarayıcıda hatırlanır, alt bilgideki
// "Çerez ayarları" ile değiştirilebilir. Kimlik (data-ga) boşsa hiçbir şey yapılmaz.
(() => {
  const box = document.getElementById("consent");
  const id = box?.dataset.ga;
  if (!box || !id) return;
  const KEY = "nino-consent";
  const load = () => {
    if (window.__ninoGa) return;
    window.__ninoGa = true;
    window.dataLayer = window.dataLayer || [];
    window.gtag = function () { window.dataLayer.push(arguments); };
    window.gtag("js", new Date());
    window.gtag("config", id, { anonymize_ip: true });
    const s = document.createElement("script");
    s.async = true;
    s.src = "https://www.googletagmanager.com/gtag/js?id=" + encodeURIComponent(id);
    document.head.append(s);
  };
  let choice = null;
  try { choice = localStorage.getItem(KEY); } catch { /* boş */ }
  if (choice === "yes") load();
  else if (choice !== "no") box.hidden = false;
  box.querySelectorAll("[data-consent]").forEach((b) => b.addEventListener("click", () => {
    const yes = b.dataset.consent === "yes";
    try { localStorage.setItem(KEY, yes ? "yes" : "no"); } catch { /* boş */ }
    box.hidden = true;
    if (yes) load();
  }));
  document.querySelectorAll("[data-consent-reset]").forEach((a) => {
    a.hidden = false;
    a.addEventListener("click", (e) => { e.preventDefault(); box.hidden = false; });
  });
})();

// Ziyaretçi sayacı: sayfa açılışında tek sinyal (dil ve gelinen site). Çerez yok; sunucu IP saklamaz.
try {
  fetch("https://nino-pool.y-demirbag2506.workers.dev/v1/site-hit", { method: "POST", keepalive: true,
    body: JSON.stringify({ lang: document.documentElement.lang || "tr", ref: document.referrer || "" }) }).catch(() => {});
} catch { /* sayılmasa da olur */ }

// İndirme sayısı: sunucudaki güncel toplam, binlik basamağa yuvarlanmış ("16.000+" → "17.000+"), sayfanın dilinde.
(() => {
  const els = document.querySelectorAll("[data-downloads]");
  if (!els.length) return;
  fetch("https://nino-pool.y-demirbag2506.workers.dev/v1/site-stats").then((r) => r.json()).then((b) => {
    const n = Number(b?.downloads);
    if (!(n > 0)) return;
    const text = new Intl.NumberFormat(document.documentElement.lang || "tr", { numberingSystem: "latn" }).format(Math.floor(n / 1000) * 1000) + "+";
    els.forEach((el) => { el.textContent = text; });
  }).catch(() => {});
})();

(() => {
  const API = "https://nino-pool.y-demirbag2506.workers.dev/v1/assistant";
  const root = document.getElementById("nino-chat");
  if (!root) return;
  const t = root.dataset;
  const lang = document.documentElement.lang || "tr";
  const KEY = "nino-chat-" + lang;

  const $ = (sel) => root.querySelector(sel);
  const toggle = $(".nc-toggle");
  const panel = $(".nc-panel");
  const list = $(".nc-list");
  const chips = $(".nc-chips");
  const form = $(".nc-form");
  const input = $(".nc-input");

  let state = { messages: [], options: [t.s1, t.s2, t.s3] };
  try { const saved = JSON.parse(sessionStorage.getItem(KEY) || "null"); if (saved?.messages) state = saved; } catch { /* boş */ }
  let busy = false;
  const save = () => { try { sessionStorage.setItem(KEY, JSON.stringify(state)); } catch { /* boş */ } };

  // Cevaptaki adresleri bağlantı yapar; geri kalan her şey düz yazı (HTML olarak yorumlanmaz).
  const linkify = (el, text) => {
    const re = /(https?:\/\/[^\s)]+)/g;
    let last = 0, m;
    while ((m = re.exec(text))) {
      el.append(text.slice(last, m.index));
      const a = document.createElement("a");
      a.href = m[1]; a.textContent = m[1]; a.target = "_blank"; a.rel = "noopener";
      el.append(a);
      last = m.index + m[1].length;
    }
    el.append(text.slice(last));
  };

  const bubble = (role, text, extra = "") => {
    const li = document.createElement("li");
    li.className = "nc-msg nc-" + role + (extra ? " " + extra : "");
    linkify(li, text);
    list.append(li);
    return li;
  };

  const render = () => {
    list.textContent = "";
    bubble("bot", t.greeting);
    for (const m of state.messages) bubble(m.role === "user" ? "me" : "bot", m.text);
    chips.textContent = "";
    for (const o of busy ? [] : state.options || []) {
      if (!o) continue;
      const b = document.createElement("button");
      b.type = "button"; b.className = "nc-chip"; b.textContent = o;
      b.addEventListener("click", () => send(o));
      chips.append(b);
    }
    list.scrollTop = list.scrollHeight;
  };

  const installId = () => {
    let id = localStorage.getItem("nino-web-id");
    if (!id) { id = "web-" + crypto.randomUUID(); try { localStorage.setItem("nino-web-id", id); } catch { /* boş */ } }
    return id;
  };

  async function send(text) {
    text = String(text || "").trim().slice(0, 2000);
    if (!text || busy) return;
    busy = true;
    state.messages.push({ role: "user", text });
    state.options = [];
    render();
    const wait = bubble("bot", t.thinking, "nc-wait");
    list.scrollTop = list.scrollHeight;
    try {
      const res = await fetch(API, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ v: 1, install: installId(), platform: "web", app: "site", language: lang,
          messages: state.messages.slice(-24).map((m) => ({ role: m.role, text: m.text })) }),
      });
      const body = await res.json().catch(() => ({}));
      if (res.status === 429) state.messages.push({ role: "assistant", text: t.limit });
      else if (!res.ok || !body.ok || typeof body.reply !== "string") state.messages.push({ role: "assistant", text: t.error });
      else { state.messages.push({ role: "assistant", text: body.reply }); state.options = Array.isArray(body.options) ? body.options.slice(0, 6) : []; }
    } catch {
      state.messages.push({ role: "assistant", text: t.error });
    }
    wait.remove();
    busy = false;
    save();
    render();
    input.focus();
  }

  const open = (yes) => {
    root.classList.toggle("open", yes);
    toggle.setAttribute("aria-expanded", String(yes));
    panel.hidden = !yes;
    if (yes) { render(); setTimeout(() => input.focus(), 50); }
  };
  toggle.addEventListener("click", () => open(!root.classList.contains("open")));
  $(".nc-close").addEventListener("click", () => { open(false); toggle.focus(); });
  document.addEventListener("keydown", (e) => { if (e.key === "Escape" && root.classList.contains("open")) { open(false); toggle.focus(); } });
  form.addEventListener("submit", (e) => { e.preventDefault(); const v = input.value; input.value = ""; send(v); });
  // Sayfadaki "Nino'ya Sor" bölümündeki düğme de pencereyi açar.
  document.querySelectorAll("[data-open-chat]").forEach((b) => b.addEventListener("click", (e) => { e.preventDefault(); open(true); }));
})();
