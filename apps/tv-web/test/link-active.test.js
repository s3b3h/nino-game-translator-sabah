// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
//
// Gönderici durumu (NinoCore protokol.md "Gönderici durumu"): iki gönderici aynı TV'ye yayın yaparken (fişi çıkık Mac +
// çeviri yapan iPhone) TV boştaki göndericiye takılı kalmamalı.
'use strict';

const test = require('node:test');
const assert = require('node:assert');
require('../src/js/protocol.js');
require('../src/js/link.js');
const sender = require('../tools/fake-sender.js');
const P = globalThis.Nino.protocol;

class FetchXHR {
  open(method, url) { this.url = url; }
  send() {
    const ctrl = new AbortController();
    const t = setTimeout(() => ctrl.abort(), this.timeout || 1200);
    fetch(this.url, { signal: ctrl.signal })
      .then(async (r) => { this.status = r.status; this.responseText = await r.text(); clearTimeout(t); this.onload(); })
      .catch(() => { clearTimeout(t); this.onerror(); });
  }
}

function makeLink(extra = {}) {
  const seen = { commands: [], status: [] };
  const saved = {};
  const link = new globalThis.Nino.Link(Object.assign({
    env: { WebSocket: globalThis.WebSocket, XMLHttpRequest: FetchXHR, setTimeout, clearTimeout, setInterval, clearInterval },
    timing: { idleScanMs: 300, watchMs: 100 },
    platform: { localAddress: (cb) => cb('127.0.0.1') },
    store: { get: (k) => saved[k], set: (k, v) => { saved[k] = v; } },
    name: () => 'Test TV',
    model: () => '',
    onStatus: (k) => seen.status.push(k),
    onCommand: (c) => seen.commands.push(c),
    onDrop: () => {}
  }, extra));
  return { link, seen, saved };
}

function until(check, ms = 5000) {
  return new Promise((resolve, reject) => {
    const start = Date.now();
    (function poll() {
      if (check()) return resolve();
      if (Date.now() - start > ms) return reject(new Error('zaman aşımı'));
      setTimeout(poll, 20);
    })();
  });
}

test('state mesajı ve eski SSE olayı komut olur; tarama cevabındaki active okunur', () => {
  assert.deepStrictEqual(P.fromLegacy('state', { active: false }), { kind: 'state', active: false });
  assert.deepStrictEqual(P.fromLegacy('state', {}), { kind: 'state', active: true });
  assert.deepStrictEqual(P.toCommand({ type: 'state', active: false }), { kind: 'state', active: false });
  assert.deepStrictEqual(P.senderState('{"app":"nino","type":"info","role":"sender","active":false}'), { active: false });
  assert.deepStrictEqual(P.senderState('{"app":"nino","type":"info","role":"sender"}'), { active: true });
  assert.strictEqual(P.senderState('{"app":"nino","type":"info"}'), null);
  assert.deepStrictEqual(P.senderState('nino', true), { active: true });            // eski /hello
  assert.deepStrictEqual(P.senderState('{"app":"nino","active":false}', true), { active: false });
});

test('boştaki göndericiye bağlı TV, etkin göndericiyi bulup ona geçer; state ekrana komut olarak gitmez', async () => {
  const idle = await sender.start(0, { active: false, pingMs: 100 });
  const busy = await sender.start(0, { pingMs: 100 });
  const closed = await sender.start(0);
  const legacyPort = closed.port;
  await closed.close();
  const { link, seen, saved } = makeLink({ ports: { nino: busy.port, legacy: legacyPort } });
  try {
    link.connect('ws://127.0.0.1:' + idle.port + '/nino/ws');
    await until(() => link.address && link.address.url.indexOf(':' + busy.port + '/') > 0, 6000);
    assert.strictEqual(saved.server, 'ws://127.0.0.1:' + busy.port + '/nino/ws');
    await until(() => busy.received.some((m) => m.type === 'welcome'));
    assert.ok(!seen.commands.some((c) => c.kind === 'state'));
    assert.strictEqual(link.senderActive, true);
  } finally {
    link.stop();
    await idle.close();
    await busy.close();
  }
});

test('gönderici yeniden etkin olunca arka plan araması durur, geçiş olmaz', async () => {
  const s = await sender.start(0, { active: false, pingMs: 100 });
  const { link } = makeLink({ ports: { nino: 1, legacy: 1 } });
  try {
    link.connect('ws://127.0.0.1:' + s.port + '/nino/ws');
    await until(() => link.senderActive === false);
    assert.ok(link.idleTimer);
    s.setActive(true);
    await until(() => link.senderActive === true);
    assert.strictEqual(link.idleTimer, null);
    assert.ok(link.address.url.indexOf(':' + s.port + '/') > 0);
  } finally {
    link.stop();
    await s.close();
  }
});

test('normal taramada etkin gönderici boştakinden önce seçilir', async () => {
  // Sahte ağ: .5 boşta, .9 etkin (ikisi de yeni protokol). Bağlantı kurulmaz; yalnız seçilen adrese bakılır.
  const answers = {
    'http://10.0.0.5:47800/nino/info': '{"app":"nino","type":"info","role":"sender","active":false}',
    'http://10.0.0.9:47800/nino/info': '{"app":"nino","type":"info","role":"sender","active":true}'
  };
  class ScriptedXHR {
    open(m, url) { this.url = url; }
    send() {
      setTimeout(() => {
        if (answers[this.url]) { this.status = 200; this.responseText = answers[this.url]; this.onload(); } else this.onerror();
      }, this.url.indexOf('10.0.0.5') >= 0 ? 0 : 30);
    }
  }
  class NoSocket { constructor() { this.readyState = 0; } close() {} send() {} }
  const { link } = makeLink({
    env: { WebSocket: NoSocket, XMLHttpRequest: ScriptedXHR, setTimeout, clearTimeout, setInterval, clearInterval },
    platform: { localAddress: (cb) => cb('10.0.0.2') }
  });
  try {
    link.scan();
    await until(() => !!link.address);
    assert.strictEqual(link.address.url, 'ws://10.0.0.9:47800/nino/ws');
  } finally {
    link.stop();
  }
});

test('yalnız boştaki gönderici varsa yine ona bağlanılır (bugünkü davranış)', async () => {
  class ScriptedXHR {
    open(m, url) { this.url = url; }
    send() {
      setTimeout(() => {
        if (this.url === 'http://10.0.0.5:47800/nino/info') {
          this.status = 200;
          this.responseText = '{"app":"nino","type":"info","role":"sender","active":false}';
          this.onload();
        } else this.onerror();
      }, 0);
    }
  }
  class NoSocket { close() {} send() {} }
  const { link } = makeLink({
    env: { WebSocket: NoSocket, XMLHttpRequest: ScriptedXHR, setTimeout, clearTimeout, setInterval, clearInterval },
    platform: { localAddress: (cb) => cb('10.0.0.2') }
  });
  try {
    link.scan();
    await until(() => !!link.address);
    assert.strictEqual(link.address.url, 'ws://10.0.0.5:47800/nino/ws');
  } finally {
    link.stop();
  }
});
