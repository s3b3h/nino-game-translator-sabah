// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
'use strict';

const test = require('node:test');
const assert = require('node:assert');
const T = require('../src/js/text.js');

test('kısa yazı bölünmez', () => {
  assert.deepStrictEqual(T.wrap('Buraya gel.'), { text: 'Buraya gel.', scale: 1 });
});

test('uzun yazı iki dengeli satıra bölünür', () => {
  const text = 'Bu şehrin onu kollayacak birine ihtiyacı var ve bunu sen de benim kadar iyi biliyorsun dostum.';
  const out = T.wrap(text);
  const lines = out.text.split('\n');
  assert.strictEqual(lines.length, 2);
  assert.strictEqual(lines.join(' '), text);
  assert.ok(Math.abs(lines[0].length - lines[1].length) <= 12);
  assert.strictEqual(out.scale, 1);
  const long = T.wrap(text + ' ' + text);
  assert.ok(long.scale < 1 && long.scale >= 0.75);
  assert.strictEqual(long.text.split('\n').length, 2);
});

test('konuşan adı sonraki sözcükten ayrılmaz', () => {
  assert.strictEqual(T.words('ARTHUR: Dutch, dinle beni')[0], 'ARTHUR: Dutch,');
});

test('elle bölünmüş yazı korunur', () => {
  const text = 'Görev\n• Çatıya çık ve orada bekle, kimse seni görmesin, çok önemli bu';
  assert.strictEqual(T.wrap(text).text, text);
});

test('aynı satır kuralı', () => {
  assert.ok(T.sameLine('Kapı.', 'kapı'));
  assert.ok(T.sameLine('Kapı', 'Kapı daha fazla dayanmaz'));
  assert.ok(!T.sameLine('No!', 'Not now!'));
  assert.ok(T.sameLine('Not now!', 'now'));
  assert.ok(!T.sameLine('Merhaba', 'Güle güle'));
  assert.ok(T.sameLine('Ne?', 'ne ؟'));
});

test('Arapça algılama', () => {
  assert.ok(T.isArabic('ATREUS: مرحبا'));
  assert.ok(!T.isArabic('Merhaba'));
});

test('simge ve vurgu parçaları', () => {
  const p = T.parts('✕ ile ⟦odasına⟧ git, R2 bas, Ⓑ işareti, OPTIONS');
  assert.deepStrictEqual(p[0], { icon: 'face', key: '✕' });
  assert.deepStrictEqual(p[2], { text: 'odasına', accent: true });
  assert.ok(p.some((x) => x.icon === 'pill' && x.label === 'R2'));
  assert.ok(p.some((x) => x.icon === 'marker' && x.label === 'B'));
  assert.ok(p.some((x) => x.icon === 'pill' && x.label === 'OPTIONS'));
  assert.deepStrictEqual(T.parts('yarım ⟦ işaret'), [{ text: 'yarım  işaret' }]);
});

test('altyazı ekran çevirisi parçasıyla çakışırsa üstüne çıkar', () => {
  const sub = { left: 749, top: 955, right: 1171, bottom: 990 };
  const strip = { left: 791, top: 958, right: 1083, bottom: 1013 };
  assert.strictEqual(T.lift(sub, [strip], 13), 990 - 958 + 13);
  assert.strictEqual(T.lift(sub, [{ left: 0, top: 1000, right: 1920, bottom: 1040 }], 13), 0);
  assert.strictEqual(T.lift(sub, [{ left: 1200, top: 950, right: 1300, bottom: 1000 }], 13), 0);
  // İkinci engel: ilk itişten sonra üstteki parçaya çarparsa onun da üstüne.
  const upper = { left: 700, top: 905, right: 900, bottom: 935 };
  const up = T.lift(sub, [strip, upper], 13);
  assert.ok(sub.bottom - up <= upper.top - 13);
});

test('otomatik boya kullanıcının yazı boyu çarpan olarak uygulanır', () => {
  // Varsayılan ayarda otomatik boy oyunun satırından %25 büyük; kullanıcı ayarı bunun üstüne çarpılır.
  assert.strictEqual(T.AUTO_BOOST, 1.25);
  assert.strictEqual(T.autoFont(40, 46, 1080), 50);
  assert.strictEqual(T.autoFont(40, 69, 1080), 75);
  assert.strictEqual(T.autoFont(40, 23, 1080), 25);
  assert.strictEqual(T.autoFont(40, undefined, 1080), 50);
  assert.strictEqual(T.autoFont(40, 400, 1080), Math.round(40 * 1.25 * 2.5)); // çarpan en çok 2,5
  assert.strictEqual(T.autoFont(80, 200, 720), Math.round(720 * 0.14)); // ekran yüksekliğinin %14'ünü geçmez
});

test('konuşanın adı: speaker alanı ya da büyük harfli AD: etiketi', () => {
  assert.deepStrictEqual(T.speakerOf('ARTHUR: Dutch, dinle beni'), { label: 'ARTHUR:', rest: ' Dutch, dinle beni', inText: true });
  assert.deepStrictEqual(T.speakerOf('UNCLE JACK: Selam'), { label: 'UNCLE JACK:', rest: ' Selam', inText: true });
  assert.strictEqual(T.speakerOf('Not: bu bir açıklama'), null);            // küçük harfli sözcük ad değil
  assert.strictEqual(T.speakerOf('Saat 10:30 oldu'), null);
  assert.strictEqual(T.speakerOf('ملاحظة: هذا شرح'), null);                 // Arapçada yalnız speaker alanı
  assert.deepStrictEqual(T.speakerOf('Lucia: Gidelim.', 'Lucia'), { label: 'Lucia:', rest: ' Gidelim.', inText: true });
  assert.deepStrictEqual(T.speakerOf('Gidelim.', 'Lucia'), { label: 'Lucia:', rest: ' Gidelim.', inText: false });
  assert.deepStrictEqual(T.speakerOf('آرثر: لنذهب', 'آرثر'), { label: 'آرثر:', rest: ' لنذهب', inText: true });
});

test('tuş yer tutucusu: icons listesinden simge olur, bulunamazsa hiç görünmez', () => {
  const icons = [{ id: 'T1', name: 'dpad-up' }, { id: 'T2', name: 'Cross' }, { id: 'T3', png: 'iVBORw0KGgo=' }, { id: 'T4', name: 'r2' }];
  const p = T.parts('Ortağınla etkileşim için ⟦T1⟧ tuşunu basılı tut, ⟦T2⟧ ya da ⟦T3⟧ ve ⟦T4⟧, ⟦T9⟧ yok', icons);
  assert.deepStrictEqual(p.filter((x) => x.icon).map((x) => x.icon), ['cross-pad', 'face', 'image', 'pill']);
  assert.strictEqual(p.find((x) => x.icon === 'cross-pad').dir, 'up');
  assert.strictEqual(p.find((x) => x.icon === 'image').src, 'data:image/png;base64,iVBORw0KGgo=');
  assert.strictEqual(p.find((x) => x.icon === 'pill').label, 'R2');
  const visible = p.filter((x) => !x.icon).map((x) => x.text).join('');
  assert.ok(!/T\d|⟦|⟧/.test(visible), visible);
  // Simge listesi hiç yoksa da yer tutucu görünmez; vurgu işareti (⟦sözcük⟧) eskisi gibi çalışır.
  const none = T.parts('⟦T1⟧ ile ⟦odaya⟧ git');
  assert.deepStrictEqual(none, [{ text: ' ile ' }, { text: 'odaya', accent: true }, { text: ' git' }]);
  // Bozuk PNG metni resim sayılmaz.
  assert.deepStrictEqual(T.parts('⟦T1⟧', [{ id: 'T1', png: '<script>' }]), []);
});

test('yer tutucu satır bölmede tek sözcük gibi kalır', () => {
  const text = 'Ortağınla etkileşime geçmek için ⟦T1⟧ tuşunu basılı tut ve sonra arabaya binip limana doğru hızla sür';
  const w = T.wrap(text);
  assert.strictEqual(w.text.split('\n').length, 2);
  assert.ok(w.text.includes('⟦T1⟧'));
});

test('kesme işaretleri (\' ve ’) hiçbir adımda silinmez', () => {
  for (const text of ["KIRK: Skunk ape'i aktif olarak takip ediyorum.", 'Yakındaki ATM’leri bulmak için BuckMe’yi kullan', "BUCKME'YE PARA YATIR"]) {
    const shown = T.parts(T.wrap(text).text).map((p) => p.text || '').join('').replace(/\n/g, ' ');
    assert.strictEqual(shown, text);
  }
  const who = T.speakerOf("KIRK: Skunk ape'i aktif");
  assert.strictEqual(who.rest, " Skunk ape'i aktif");
});

test('vurgu sözcükleri simge sanılmaz; ⟦ ⟧ işaretleri görünmez (görev şeridi örnekleri)', () => {
  for (const [text, word, rest] of [['⟦Vicki⟧ ile buluş', 'Vicki', ' ile buluş'], ['⟦Arabaya⟧ bin.', 'Arabaya', ' bin.'], ["⟦Lucia'yla⟧ buluş", "Lucia'yla", ' buluş']]) {
    const p = T.parts(T.wrap(text).text, [{ id: 'T1', name: 'cross' }]);
    assert.deepStrictEqual(p, [{ text: word, accent: true }, { text: rest }]);
  }
  // Yalnız ⟦T+sayı⟧ ve icons'ta karşılığı olan simge olur; "T" ile başlayan sözcük vurgudur.
  assert.deepStrictEqual(T.parts('⟦Tom⟧ geldi', [{ id: 'T1', name: 'cross' }]), [{ text: 'Tom', accent: true }, { text: ' geldi' }]);
});

// --- Japonca ---

test('Japonca yazıdan anlaşılır: kana ya da yalnız kanji; Türkçe, Arapça ve Korece değil', () => {
  assert.strictEqual(T.languageOf('ここで待っていろ。'), 'ja');
  assert.strictEqual(T.languageOf('了解。'), 'ja');
  assert.strictEqual(T.languageOf('Buraya gel.'), '');
  assert.strictEqual(T.languageOf('تعال إلى هنا'), '');
  assert.strictEqual(T.languageOf('여기로 와 漢字'), '');
});

test('kısa Japonca yazı bölünmez', () => {
  assert.deepStrictEqual(T.wrap('ここで待っていろ。'), { text: 'ここで待っていろ。', scale: 1 });
});

test('boşluksuz uzun Japonca yazı harf aralarından iki dengeli satıra bölünür, Japonca kurallarla', () => {
  const text = 'この街には彼を見守る誰かが必要だ。「お前もそれは俺と同じくらいよく分かっているはずだ」と彼は言った。';
  const out = T.wrap(text);
  const lines = out.text.split('\n');
  assert.strictEqual(lines.length, 2);
  assert.strictEqual(lines.join(''), text);
  for (const line of lines) {
    assert.ok(!/^[、。」』）！？ーっゃゅょ]/.test(line), 'satır başı: ' + line);
    assert.ok(!/[「『（]$/.test(line), 'satır sonu: ' + line);
    assert.ok(T.textWidth(line) <= Math.ceil(T.LINE_CHARS / out.scale) + 2, 'genişlik: ' + line);
  }
  assert.ok(Math.abs(T.textWidth(lines[0]) - T.textWidth(lines[1])) <= 6);
});

test('Japonca bölmede tuş yer tutucusu ve Latin sözcük bölünmez, boşluk eklenmez', () => {
  const text = 'ドアを開けるには⟦T1⟧を押してから、PlayStationの画面で確認してください。その後、もう一度⟦T2⟧を押して戻ってください。';
  const out = T.wrap(text);
  assert.strictEqual(out.text.split('\n').length, 2);
  assert.strictEqual(out.text.replace('\n', ''), text);
  assert.ok(out.text.includes('⟦T1⟧') && out.text.includes('⟦T2⟧') && out.text.includes('PlayStation'));
});

test('büyüyen Japonca satır öncekinin devamı sayılır', () => {
  assert.ok(T.sameLine('ここで待っていろ', 'ここで待っていろ。すぐ戻る。'));
  assert.ok(!T.sameLine('ここで待っていろ。', 'もう行くぞ。'));
});

test('baştaki boşluk Japonca bölmeyi bozmaz', () => {
  const text = ' この街には彼を見守る誰かが必要だ。お前もそれは俺と同じくらいよく分かっているはずだと彼は言った。';
  assert.strictEqual(T.wrap(text).text.split('\n').length, 2);
});
