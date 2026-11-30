-- SPDX-License-Identifier: AGPL-3.0-only
-- ninogametranslator.com ziyaretçi sayacı (src/site.js). Çerez yok, IP saklanmaz: tekil ziyaretçi, IP + tarayıcı
-- bilgisinin dönemle (gün / ay) tuzlanmış özetiyle sayılır; özet dönem geçince işe yaramaz ve silinir.

-- Günlük toplam: sayfa görüntüleme ve tekil ziyaretçi.
CREATE TABLE IF NOT EXISTS site_daily (
  day      INTEGER PRIMARY KEY,         -- gün (unix gün numarası, UTC)
  views    INTEGER NOT NULL DEFAULT 0,
  visitors INTEGER NOT NULL DEFAULT 0
);

-- Dönem içinde görülen ziyaretçi özetleri ('d<gün>' ya da 'm<yyyymm>'); tekil sayım için. Günlükler 2, aylıklar 40 gün tutulur.
CREATE TABLE IF NOT EXISTS site_seen (
  period  TEXT NOT NULL,
  visitor TEXT NOT NULL,
  at      INTEGER NOT NULL,
  PRIMARY KEY (period, visitor)
) WITHOUT ROWID;

-- Aylık tekil ziyaretçi.
CREATE TABLE IF NOT EXISTS site_monthly (
  month    INTEGER PRIMARY KEY,         -- yyyymm
  visitors INTEGER NOT NULL DEFAULT 0
);

-- Günlük kırılımlar: sayfanın dili ve gelinen site (yalnız alan adı).
CREATE TABLE IF NOT EXISTS site_parts (
  day  INTEGER NOT NULL,
  kind TEXT    NOT NULL,                -- 'lang' | 'ref'
  name TEXT    NOT NULL,
  n    INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (day, kind, name)
) WITHOUT ROWID;
