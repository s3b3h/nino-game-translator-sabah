#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-only
# Copyright (C) 2026 Nino contributors
"""Telefondan TV kurulumu için TV paketlerini kaynaktan üretip uygulama paketine koyar.

Kullanım: tv-packages.py <çıktı klasörü>   (Xcode derleme adımı; <çıktı>/tv/ altına yazar)

- nino-samsung.wgt: tv-webos (ortak dosyalar) + tv-tizen (Tizen'e özgü). İmzasızdır; telefon kurarken TV'ye özel
  Samsung sertifikasıyla imzalar.
- nino-lg.ipk: tv-webos'tan, webOS paket düzeninde (ar: debian-binary, control.tar.gz, data.tar.gz).
- nino-tv.apk: yalnız NINO_TV_APK ortam değişkeni bir APK gösteriyorsa ve paket kimliği com.ninotranslator.tv ise.
  Uygulama Android TV paketini normalde GitHub'daki son sürümden indirir.
Çıktı her derlemede aynıdır (sabit tarihler, sıralı dosyalar); internet gerekmez.
"""
import gzip
import io
import os
import re
import struct
import sys
import tarfile
import zipfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
WEB = os.path.join(ROOT, "tv-webos")
TIZEN = os.path.join(ROOT, "tv-tizen")
APP_ID = "com.ninotranslator.tv"
STAMP = (1980, 1, 1, 0, 0, 0)


def read(path):
    with open(path, "rb") as f:
        return f.read()


def samsung_files():
    """(paketteki ad, içerik) listesi."""
    out = {}
    for name in ["app.js", "i18n.js", "config.js", "style.css", "largeIcon.png", "logo.png", "nino-bot.png", "nino-badge.png"]:
        out[name] = read(os.path.join(WEB, name))
    for name in sorted(os.listdir(os.path.join(WEB, "fonts"))):
        out["fonts/" + name] = read(os.path.join(WEB, "fonts", name))
    # Tizen'in uygulama simgesi büyüktür; sayfadaki küçük simge başka adla durur.
    out["panel-icon.png"] = read(os.path.join(WEB, "icon.png"))
    for name in ["platform.js", "config.xml", "icon.png"]:
        out[name] = read(os.path.join(TIZEN, name))
    page = read(os.path.join(WEB, "index.html")).decode("utf-8")
    page = page.replace('src="icon.png"', 'src="panel-icon.png"')
    # Samsung'un ürün API'leri (ekran koruyucu için) platform.js'ten önce yüklenir.
    page = page.replace('  <script src="platform.js"></script>',
                        '  <script src="$WEBAPIS/webapis/webapis.js"></script>\n  <script src="platform.js"></script>', 1)
    out["index.html"] = page.encode("utf-8")
    return out


def write_wgt(path):
    # Sıkıştırmasız: telefondaki imzalayıcı da deflate okur, ama TV'ye giden imzalı paket zaten sıkıştırmasız yazılır.
    with zipfile.ZipFile(path, "w", zipfile.ZIP_STORED) as z:
        for name, data in sorted(samsung_files().items()):
            z.writestr(zipfile.ZipInfo(name, STAMP), data)
    config = read(os.path.join(TIZEN, "config.xml")).decode("utf-8")
    m = re.search(r'<widget[^>]*\sversion="([0-9.]+)"', config, re.S)
    return m.group(1) if m else "?"


def tar_gz(entries):
    """entries: [(ad, içerik ya da None=klasör)] → gzip'li tar (sabit tarih ve sahip)."""
    raw = io.BytesIO()
    with tarfile.open(fileobj=raw, mode="w", format=tarfile.USTAR_FORMAT) as t:
        for name, data in entries:
            info = tarfile.TarInfo(name)
            info.mtime = 315532800
            info.uid = info.gid = 0
            info.uname = info.gname = "root"
            if data is None:
                info.type = tarfile.DIRTYPE
                info.mode = 0o755
                t.addfile(info)
            else:
                info.size = len(data)
                info.mode = 0o644
                t.addfile(info, io.BytesIO(data))
    out = io.BytesIO()
    with gzip.GzipFile(fileobj=out, mode="wb", mtime=0) as g:
        g.write(raw.getvalue())
    return out.getvalue()


def ar_member(name, data):
    head = f"{name:<16}{0:<12}{0:<6}{0:<6}{'100644':<8}{len(data):<10}`\n".encode("ascii")
    return head + data + (b"\n" if len(data) % 2 else b"")


def write_ipk(path):
    import json
    info = json.loads(read(os.path.join(WEB, "appinfo.json")))
    version = info["version"]
    assert info["id"] == APP_ID, "tv-webos/appinfo.json kimliği beklenen değil: " + info["id"]
    app = f"usr/palm/applications/{APP_ID}/"
    files = []
    for dirpath, dirnames, names in os.walk(WEB):
        dirnames.sort()
        for n in sorted(names):
            full = os.path.join(dirpath, n)
            files.append((app + os.path.relpath(full, WEB).replace(os.sep, "/"), read(full)))
    package_info = json.dumps({"id": APP_ID, "version": version, "app": APP_ID}, indent=2).encode("utf-8")
    dirs = ["usr/", "usr/palm/", "usr/palm/applications/", "usr/palm/packages/", app,
            f"usr/palm/packages/{APP_ID}/"]
    dirs += sorted({app + os.path.dirname(n[len(app):]) + "/" for n, _ in files if "/" in n[len(app):]})
    data = tar_gz([(d, None) for d in dirs] + files + [(f"usr/palm/packages/{APP_ID}/packageinfo.json", package_info)])
    size = sum(len(d) for _, d in files) + len(package_info)
    control = (f"Package: {APP_ID}\nVersion: {version}\nSection: misc\nPriority: optional\nArchitecture: all\n"
               f"Installed-Size: {size}\nMaintainer: N/A <nobody@example.com>\nDescription: This is a webOS application.\n"
               "webOS-Package-Format-Version: 2\nwebOS-Packager-Version: x.y.x\n").encode("utf-8")
    with open(path, "wb") as f:
        f.write(b"!<arch>\n")
        f.write(ar_member("debian-binary", b"2.0\n"))
        f.write(ar_member("control.tar.gz", tar_gz([("control", control)])))
        f.write(ar_member("data.tar.gz", data))
    return version


def apk_package(path):
    """İkili AndroidManifest.xml'den paket kimliği (yoksa None)."""
    try:
        data = zipfile.ZipFile(path).read("AndroidManifest.xml")
    except Exception:
        return None
    u16 = lambda o: struct.unpack_from("<H", data, o)[0]
    u32 = lambda o: struct.unpack_from("<I", data, o)[0]
    strings, p = [], 8
    while p + 8 <= len(data):
        kind, header, size = u16(p), u16(p + 2), u32(p + 4)
        if size == 0:
            break
        if kind == 0x0001:
            count, flags, start = u32(p + 8), u32(p + 16), u32(p + 20)
            for i in range(count):
                q = p + start + u32(p + header + 4 * i)
                if flags & 0x100:
                    q += 2 if data[q] & 0x80 else 1
                    n = data[q]
                    if n & 0x80:
                        n, q = ((n & 0x7F) << 8) | data[q + 1], q + 2
                    else:
                        q += 1
                    strings.append(data[q:q + n].decode("utf-8", "replace"))
                else:
                    n = u16(q)
                    strings.append(data[q + 2:q + 2 + 2 * n].decode("utf-16-le", "replace"))
        elif kind == 0x0102:
            body = p + header
            if strings[u32(body + 4)] == "manifest":
                start, step, count = u16(body + 8), u16(body + 10), u16(body + 12)
                for i in range(count):
                    a = body + start + i * step
                    if strings[u32(a + 4)] == "package":
                        raw = u32(a + 8)
                        return strings[raw] if raw != 0xFFFFFFFF else None
        p += size
    return None


def main():
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    out = os.path.join(sys.argv[1], "tv")
    os.makedirs(out, exist_ok=True)
    # Yayında güncel LG/Samsung paketleri (apps/tv-web, tools/package.py çıktısı) kullanılır: NINO_TV_DIST klasöründeki
    # en yeni `com.ninotranslator.tv_*_all.ipk` ve `nino-samsung_*.wgt`. Yoksa eski kaynaktan üretilir (29 Kasım: yayın
    # derlemeleri farkında olmadan 4.0.3'lük eski TV uygulamasını gömüyordu).
    import glob
    dist = os.environ.get("NINO_TV_DIST")
    ipk = sorted(glob.glob(os.path.join(dist, "com.ninotranslator.tv_*_all.ipk"))) if dist else []
    wgt = sorted(glob.glob(os.path.join(dist, "nino-samsung_*.wgt"))) if dist else []
    if ipk and wgt:
        for src, name in ((wgt[-1], "nino-samsung.wgt"), (ipk[-1], "nino-lg.ipk")):
            with open(os.path.join(out, name), "wb") as f:
                f.write(read(src))
        print("TV paketleri (hazır):", os.path.basename(wgt[-1]), "·", os.path.basename(ipk[-1]))
    else:
        if dist:
            print(f"warning: NINO_TV_DIST ({dist}) içinde ipk/wgt yok; eski kaynaktan üretiliyor")
        if os.path.isdir(WEB):
            print("TV paketleri:", "Samsung", write_wgt(os.path.join(out, "nino-samsung.wgt")),
                  "· LG", write_ipk(os.path.join(out, "nino-lg.ipk")))
        else:
            # Açık depoda (GitHub deneme derlemesi) eski kaynak yok; LG/Samsung paketi gömülmez, uygulama yine derlenir.
            print(f"warning: LG/Samsung paketi gömülmedi: NINO_TV_DIST verilmedi ve {WEB} yok")
    apk = os.environ.get("NINO_TV_APK")
    target = os.path.join(out, "nino-tv.apk")
    if not apk:
        # Xcode'dan derlerken ortam değişkeni gelmez: depodaki bilinen yerlere bakılır (kimliği doğru olan ilk APK).
        import glob
        found = sorted(glob.glob(os.path.join(ROOT, "dist", "tv-app", "nino-androidtv_*.apk")), reverse=True)
        found += glob.glob(os.path.join(ROOT, "tv-android", "app", "build", "outputs", "apk", "sideload", "release", "*.apk"))
        apk = next((p for p in found if apk_package(p) == APP_ID), None)
    if apk:
        package = apk_package(apk)
        if package == APP_ID:
            with open(target, "wb") as f:
                f.write(read(apk))
            print("Android TV paketi gömüldü:", apk)
        else:
            print(f"warning: NINO_TV_APK paketi {package!r}, {APP_ID} değil; gömülmedi")
    elif os.path.exists(target):
        os.remove(target)
    return 0


if __name__ == "__main__":
    sys.exit(main())
