// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
//
// TV arayüz metinlerinin dili: Türkçe, Arapça, öbür diller (Japonca dahil) İngilizce.
'use strict';

const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const SOURCE = fs.readFileSync(path.join(__dirname, '..', 'src', 'js', 'strings.js'), 'utf8');

function load(language) {
  const nodes = [{ attrs: {}, textContent: '', getAttribute: () => 'testLine', setAttribute(k, v) { this.attrs[k] = v; } }];
  const window = { navigator: { language }, document: { querySelectorAll: () => nodes } };
  vm.runInNewContext(SOURCE, { window });
  window.Nino.fillTexts();
  return { Nino: window.Nino, node: nodes[0] };
}

test('Japonca TV arayüzü İngilizceye düşer, yazı yönü değişmez', () => {
  const { Nino, node } = load('ja-JP');
  assert.strictEqual(Nino.language, 'en');
  assert.strictEqual(Nino.say('testLine'), 'Test line: can you see this over the game?');
  assert.strictEqual(node.textContent, 'Test line: can you see this over the game?');
  assert.strictEqual(node.attrs.dir, undefined);
});

test('Türkçe ve Arapça kendi metinleriyle', () => {
  assert.strictEqual(load('tr-TR').Nino.language, 'tr');
  const ar = load('ar-SA');
  assert.strictEqual(ar.Nino.language, 'ar');
  assert.strictEqual(ar.node.attrs.dir, 'rtl');
});
