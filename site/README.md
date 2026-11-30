# Nino web sitesi

Nino'nun tanıtım sayfası ve gizlilik politikası. Düz HTML; derleme adımı, dış yazı tipi, CDN, izleme ya da analiz kodu yok.

## `public/` içinde ne var

| Dosya | Ne işe yarar |
|---|---|
| `index.html` | Tanıtım sayfası (Türkçe, sonunda kısa İngilizce bölüm). CSS sayfanın içinde. |
| `gizlilik.html` | Gizlilik politikası (Türkçe + İngilizce). İçeriği depo kökündeki `PRIVACY.md` ile aynıdır; `PRIVACY.md` değişince bu sayfa da güncellenmeli. Mağazalar `<site>/gizlilik` adresine bağlanır, bu adres değişmemeli. |
| `ar/kurulum.html` | Arapça kurulum rehberi (`/ar/kurulum`): beş adım, TV listesi, video yeri. Görseller iOS uygulamasının Arapça ekranları. |
| `rehber/index.html` | Eski rehber adresleri için yönlendirme: `/rehber/` → `#kurulum`, `#samsung` ve `#lg` → `#tv`, `#android-tv` → `#android-tv-elle`, `#iphone` → `#kurulum`, `#fis` → `#nasil`. |
| `.htaccess` | Apache için: `/gizlilik` → `gizlilik.html`, `/x.html` → `/x` yönlendirmesi, güvenlik başlıkları, `/img/` için uzun önbellek. |
| `_headers` | Aynı başlıklar Cloudflare Pages biçiminde. |
| `img/` | Sitenin görselleri (`docs/nino/v4`, `docs/nino/ekranlar` ve `nino/brand` kaynaklı; webp). `og.png` paylaşım görseli (1200×630). |

## Yerelde bakmak

```bash
python3 -m http.server 8000 -d site/public
```

Sonra tarayıcıda `http://localhost:8000/` açın. Python'un basit sunucusu uzantısız adresleri tanımaz:
gizlilik sayfası yerelde `http://localhost:8000/gizlilik.html` adresindedir (`/gizlilik` yalnız gerçek sunucuda çalışır).

## Diller

Site 13 dilde: Türkçe (`/`), İngilizce (`/en/`) ve Nino'nun öbür çeviri dilleri (`/ar/`, `/ja/`, `/id/`, `/hi/`, `/vi/`,
`/th/`, `/nl/`, `/ur/`, `/ms/`, `/bn/`, `/tl/`). Sayfalar elle düzeltilmez, üretilir:

- `src/page.html`: tek kalıp, metinlerin yerinde `{{anahtar}}`
- `src/site.css`: ortak stil (yayında `/site.css`)
- `i18n/<dil>.json`: metinler; `tr.json` asıl kaynak, yeni anahtar önce oraya eklenir, sonra öbür dillere
- `build.mjs`: kalıp + metinler → `public/index.html` ve `public/<dil>/index.html`; eksik anahtar varsa söyler

```bash
node site/build.mjs && cd site && npx wrangler deploy
```

Sağ üstteki bayraklı dil seçici JavaScript'siz çalışır (`<details>`; fareyle üstüne gelince de açılır).
Arapça ve Urduca sayfalar sağdan soladır.

## Yayın

Canlı adres **https://ninogametranslator.com** (www da aynı yere gider). Site Cloudflare Workers'ın statik dosya
özelliğiyle yayımlanır; ayarlar `site/wrangler.jsonc` içinde, kod yoktur:

```bash
cd site && npx wrangler deploy
```

`/gizlilik` → `gizlilik.html` eşlemesini Cloudflare kendisi yapar; bilinmeyen adreslerde `404.html` gösterilir.
`_headers` güvenlik başlıklarını verir, `.assetsignore` `.htaccess`'i yayından çıkarır.

Eski adres `https://yunusdemirbag.github.io/nino-game-translator/` (açık depodaki `gh-pages` dalı) olduğu gibi kalır;
TV'lerin indirdiği `tv.apk` ve `is.gd/ninotvapk` kısa bağlantısı oraya gider. GitHub Pages'e özel alan adı **bağlanmaz**:
bağlanırsa github.io adresleri yönlendirmeye döner ve TV'deki Downloader yönlendirmeli dosyayı indiremez.

## Kurulum videosu

Ana sayfadaki `#kurulum` bölümünde ve `ar/kurulum.html`'de `.video` kutusu yer tutucudur (HTML yorumu `KURULUM VİDEOSU`). Video
hazır olunca kutunun yerine `<video controls>` ya da gömülü oynatıcı konur.

## Eski yayın adresi

GitHub Pages proje sitesi `https://yunusdemirbag.github.io/nino-game-translator/` (açık depodaki `gh-pages` dalı) hâlâ
açık. Bütün bağlantılar göreli; site hem orada hem alan adının kökünde çalışır. `canonical`, `og:image` ve `hreflang`
adresleri ninogametranslator.com'u gösterir. `gh-pages`'e yeni sayfa konursa o dalda duran `tv.apk` ve `.nojekyll`
silinmemeli.
