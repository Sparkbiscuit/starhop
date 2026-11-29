#!/usr/bin/env python3
"""Index the installed Apple Loops: pack, category, descriptors, beats, tempo, key.

Reads the CAF metadata chunks (no decoding). Writes build/music/v3/loop-index.json.
Usage: loop_index.py [--query word ...]
"""
import json, struct, sys
from pathlib import Path

ROOT = Path("/Library/Audio/Apple Loops/Apple")
OUT = Path("/Users/nichris/Desktop/Starhop/build/music/v3/loop-index.json")


def kv(body):
    n = struct.unpack(">I", body[:4])[0]
    parts = body[4:].split(b"\x00")
    d = {}
    for i in range(0, min(len(parts) - 1, 2 * n), 2):
        d[parts[i].decode("utf-8", "replace")] = parts[i + 1].decode("utf-8", "replace")
    return d


def read(path):
    f = path.read_bytes()
    p, meta, desc, frames, has_midi = 8, {}, None, None, False
    while p + 12 <= len(f):
        t = f[p:p + 4]
        n = struct.unpack(">q", f[p + 4:p + 12])[0]
        body = f[p + 12:p + 12 + n] if n >= 0 else f[p + 12:]
        if t == b"desc":
            desc = struct.unpack(">d", body[:8])[0]
            fpp = struct.unpack(">I", body[20:24])[0]
            desc = (desc, fpp)
        elif t == b"pakt":
            nvalid = struct.unpack(">q", body[8:16])[0]
            frames = nvalid
        elif t == b"uuid" and b"\x00" in body[16:]:
            try:
                d = kv(body[16:])
                if d:
                    meta.update(d)
            except Exception:
                pass
        elif t == b"info":
            meta.update({k: v for k, v in kv(body).items() if k not in meta})
        elif t in (b"midi", b"MIDI"):
            has_midi = True
        if n < 0:
            break
        p += 12 + n
    sr = desc[0] if desc else 44100.0
    dur = frames / sr if frames else None
    beats = int(meta.get("beat count", "0") or 0)
    tempo = round(beats * 60 / dur, 2) if dur and beats else None
    return {"path": str(path), "pack": path.parent.name, "name": path.stem, "dur": dur, "beats": beats,
            "tempo": tempo, "key": meta.get("key signature"), "keyType": meta.get("key type"),
            "category": meta.get("category"), "sub": meta.get("subcategory"),
            "desc": meta.get("descriptors"), "midi": has_midi}


def main():
    if OUT.exists() and "--rebuild" not in sys.argv:
        idx = json.loads(OUT.read_text())
    else:
        idx = []
        for p in sorted(ROOT.rglob("*.caf")):
            try:
                idx.append(read(p))
            except Exception as e:
                print("skip", p, e, file=sys.stderr)
        OUT.parent.mkdir(parents=True, exist_ok=True)
        OUT.write_text(json.dumps(idx, indent=0))
    q = [a.lower() for a in sys.argv[1:] if not a.startswith("--")]
    if q:
        for e in idx:
            hay = " ".join(str(e[k]) for k in ("pack", "name", "category", "sub", "desc", "key")).lower()
            if all(w in hay for w in q):
                print(f'{e["pack"][:16]:16} | {e["name"][:34]:34} | {e["category"]}/{e["sub"]} | {e["tempo"]} | {e["key"]} {e["keyType"]} | {e["beats"]}b')
    else:
        print(len(idx), "loops indexed")


if __name__ == "__main__":
    main()
