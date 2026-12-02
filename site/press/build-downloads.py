#!/usr/bin/env python3
"""Refresh the original PNGs and small, reproducible press ZIP. No site build needed."""

from pathlib import Path
import shutil
import struct
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


PRESS = Path(__file__).resolve().parent
ROOT = PRESS.parent.parent
DOWNLOADS = PRESS / "downloads"
ASSETS = (
    ("docs/marketing/social/profile-800.png", "starhop-icon.png", (800, 800)),
    ("site/img/screen-keys.png", "starhop-keys-iphone.png", (300, 652)),
    ("site/img/screen-phone.png", "starhop-one-song-iphone.png", (300, 652)),
    ("docs/marketing/store/ppo/frame-b-iphone.png", "starhop-app-store-iphone.png", (1206, 2622)),
)


def build():
    # Validate every source before changing the existing download set.
    for source, _, dimensions in ASSETS:
        header = (ROOT / source).read_bytes()[:24]
        if header[:8] != b"\x89PNG\r\n\x1a\n" or len(header) != 24:
            raise ValueError(f"Not a PNG: {source}")
        if struct.unpack(">II", header[16:24]) != dimensions:
            raise ValueError(f"Size changed: {source}. Update the page's dimensions too.")

    DOWNLOADS.mkdir(exist_ok=True)
    for source, filename, _ in ASSETS:
        shutil.copyfile(ROOT / source, DOWNLOADS / filename)

    archive = DOWNLOADS / "starhop-press-kit.zip"
    with ZipFile(archive, "w", compression=ZIP_DEFLATED, compresslevel=9) as bundle:
        for _, filename, _ in ASSETS:
            entry = ZipInfo(filename, date_time=(2026, 12, 2, 0, 0, 0))
            entry.compress_type = ZIP_DEFLATED
            entry.external_attr = 0o100644 << 16
            bundle.writestr(entry, (DOWNLOADS / filename).read_bytes(), compresslevel=9)
        note = ZipInfo("READ-ME.txt", date_time=(2026, 12, 2, 0, 0, 0))
        note.compress_type = ZIP_DEFLATED
        note.external_attr = 0o100644 << 16
        bundle.writestr(note, (
            "Starhop press images\n\n"
            "Original PNGs, at their native sizes.\n"
            "starhop-icon.png: 800 x 800\n"
            "starhop-keys-iphone.png: 300 x 652\n"
            "starhop-one-song-iphone.png: 300 x 652\n"
            "starhop-app-store-iphone.png: 1206 x 2622\n\n"
            "For a picture without album art, use Star Map in Keys.\n"
            "The other screenshots include album art. Check with the rights holders\n"
            "before publishing that art outside the App Store.\n\n"
            "https://christoforakis.com/starhop/press/\n"
            "Contact: support@christoforakis.com\n"
        ).encode("utf-8"), compresslevel=9)
    print(f"Prepared {len(ASSETS)} PNGs; ZIP is {archive.stat().st_size:,} bytes.")


if __name__ == "__main__":
    build()
