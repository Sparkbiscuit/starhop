#!/usr/bin/env python3
"""Refresh the original PNGs and small, reproducible press ZIP. No site build needed."""

from pathlib import Path
import shutil
import struct
import subprocess
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


PRESS = Path(__file__).resolve().parent
ROOT = PRESS.parent.parent
DOWNLOADS = PRESS / "downloads"
PRESS_SET = "docs/marketing/press"  # the art director's passed press set (its README says how to refresh it)
ASSETS = (
    ("docs/marketing/social/profile-800.png", "starhop-icon.png", (800, 800)),
    (f"{PRESS_SET}/starhop-star-map-iphone.png", "starhop-star-map-iphone.png", (1206, 2622)),
    (f"{PRESS_SET}/starhop-keys-iphone.png", "starhop-keys-iphone.png", (1206, 2622)),
    (f"{PRESS_SET}/starhop-one-song-iphone.png", "starhop-one-song-iphone.png", (1206, 2622)),
    (f"{PRESS_SET}/starhop-song-iphone.png", "starhop-song-iphone.png", (1206, 2622)),
    (f"{PRESS_SET}/starhop-booth-iphone.png", "starhop-booth-iphone.png", (1206, 2622)),
    (f"{PRESS_SET}/starhop-star-map-ipad.png", "starhop-star-map-ipad.png", (2064, 2752)),
    (f"{PRESS_SET}/starhop-app-store-iphone.png", "starhop-app-store-iphone.png", (1206, 2622)),
)
PREVIEWS = PRESS / "previews"  # small JPEGs the page shows; the links download the originals
PREVIEW_WIDTH = 600


def build():
    # Validate every source before changing the existing download set.
    for source, _, dimensions in ASSETS:
        header = (ROOT / source).read_bytes()[:24]
        if header[:8] != b"\x89PNG\r\n\x1a\n" or len(header) != 24:
            raise ValueError(f"Not a PNG: {source}")
        if struct.unpack(">II", header[16:24]) != dimensions:
            raise ValueError(f"Size changed: {source}. Update the page's dimensions too.")

    DOWNLOADS.mkdir(exist_ok=True)
    for stale in DOWNLOADS.glob("*.png"):
        if stale.name not in {filename for _, filename, _ in ASSETS}:
            stale.unlink()
    for source, filename, _ in ASSETS:
        shutil.copyfile(ROOT / source, DOWNLOADS / filename)

    # Previews for the page (macOS sips), so a phone doesn't load every original to see the grid.
    PREVIEWS.mkdir(exist_ok=True)
    for stale in PREVIEWS.glob("*.jpg"):
        stale.unlink()
    for _, filename, _ in ASSETS[1:]:
        subprocess.run(["sips", "--resampleWidth", str(PREVIEW_WIDTH), "-s", "format", "jpeg",
                        "-s", "formatOptions", "82", str(DOWNLOADS / filename),
                        "--out", str(PREVIEWS / filename.replace(".png", ".jpg"))],
                       check=True, capture_output=True)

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
            + "".join(f"{filename}: {w} x {h}\n" for _, filename, (w, h) in ASSETS)
            + "\n"
            "Every song, artist and cover in these screenshots is made up for\n"
            "Starhop's demo library, so they're free to publish.\n\n"
            "https://christoforakis.com/starhop/press/\n"
            "Contact: support@christoforakis.com\n"
        ).encode("utf-8"), compresslevel=9)
    print(f"Prepared {len(ASSETS)} PNGs; ZIP is {archive.stat().st_size:,} bytes.")


if __name__ == "__main__":
    build()
