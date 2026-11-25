#!/usr/bin/env python3
"""Public datasets for analysis-eval: labels, splits, and audio that never outlives its features.

Run with the standard library only, and with -I so nothing next to a downloaded file is imported:

    python3 -I Tools/analysis-eval/fetch/datasets.py labels giantsteps
    python3 -I Tools/analysis-eval/fetch/datasets.py labels fma-keys
    python3 -I Tools/analysis-eval/fetch/datasets.py fetch giantsteps --eval build/analysis-eval-release/release/analysis-eval
    python3 -I Tools/analysis-eval/fetch/datasets.py fetch fma-keys   --eval build/analysis-eval-release/release/analysis-eval
    python3 -I Tools/analysis-eval/fetch/datasets.py prune fma-keys   # drop labelled tracks that never got features
    python3 -I Tools/analysis-eval/fetch/datasets.py status

The rules (docs/plans/analyzer.md, section 2; data/LICENCES.md says what each licence allows):

* Audio is written only under build/datasets/ (ignored), and labels and feature lines only under
  Tools/analysis-eval/data/. A path outside those two is refused.
* Everything under build/datasets/, labels and archives included, counts toward a 6 GB cap. A download that
  would pass it is refused before it starts.
* Audio is deleted as soon as its features are cached: the loop fetches a batch, runs `analysis-eval
  features ... --merge`, checks the lines are in data/<set>/features.jsonl, and deletes the batch.
* Only official sources: Zenodo records, the datasets' own authors' server, the FMA metadata host. Nothing
  downloaded is ever executed or imported; archives are read with zipfile and tarfile and a member's own
  name never becomes a path.
"""
import argparse
import csv
import hashlib
import io
import json
import os
import re
import subprocess
import sys
import tarfile
import time
import urllib.error
import urllib.request
import zipfile
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
DATA = ROOT / "Tools" / "analysis-eval" / "data"
BUILD = ROOT / "build" / "datasets"
TIME_LIMIT = ROOT / "Tools" / "time-limit.sh"
CAP_BYTES = 6_000_000_000
USER_AGENT = "analysis-eval-dataset-fetch/1 (research evaluation; reads official dataset hosts only)"

# Where the labels and the audio come from, with the checksums Zenodo's API and the FMA README publish.
ZENODO = "https://zenodo.org/api/records/{record}/files/{name}/content"
GS_PLUS = dict(record="4153506", name="annotations.zip", md5="603183d92916313c97dae51edac7655f", size=408580)
GS_PLUS_AUDIO = dict(record="4153506", name="audio.zip", md5="8ec9ade888d5a88ce435d7fda031929b", size=855761126)
GS_TEMPO = dict(record="3553625", name="schreiber_new_giantsteps_tempo.zip", md5="40c8dc8a5bac3d99956b5772001ebc0d", size=8234862)
FMAKV2 = dict(record="12759100", name="fmakv2.csv", md5="3b2d16784ffbda850c8ddf0519478bfd", size=300281)
FMAK_V1 = dict(record="10719860", name="fma_keys_metadata.csv", md5="d80a03bc8659edc60e335bd7f6bdf12a", size=273309)
FMAK_AUDIO_RECORD = "10719860"
FMA_METADATA = dict(
    url="https://os.unil.cloud.switch.ch/fma/fma_metadata.zip", sha1="f0df49ffe5f2a6008d7dc83c6915b31835dfe733", size=358412441
)
GS_REPOS = {
    "key": "https://api.github.com/repos/GiantSteps/giantsteps-key-dataset/tarball/master",
    "tempo": "https://api.github.com/repos/GiantSteps/giantsteps-tempo-dataset/tarball/master",
}
# The datasets' authors' own archive of the clips, and Beatport's, which their audio_dl.sh falls back to.
GS_CLIP_HOSTS = ["https://www.cp.jku.at/datasets/giantsteps/backup/{id}.LOFI.mp3", "http://geo-samples.beatport.com/lofi/{id}.LOFI.mp3"]

# FMAK's audio sits in zips named by track-id ranges (the first three digits of the six-digit id).
FMAK_ZIPS = ["000-019", "020-039", "040-049", "050-059", "060-069", "070-079", "080-089", "090-099", "100-109", "110-124"]
FMAK_ZIP_SIZES = {
    "000-019": 4150442299, "020-039": 4556521374, "040-049": 3250881628, "050-059": 3902617703, "060-069": 3615294610,
    "070-079": 3433068795, "080-089": 5024802097, "090-099": 4825903776, "100-109": 4767776779, "110-124": 1734477426,
}

SPLIT_SALT = {"giantsteps": "giantsteps-v1", "fma-keys": "fma-keys-v1"}
# FMA tracks kept per artist in the tuning and held-out splits, so one artist can't be a fifth of a split.
FMA_EVAL_ARTIST_CAP = 12
FMA_MIN_SECONDS, FMA_MAX_SECONDS = 30, 840  # the whole-file analyzer refuses anything over 15 minutes


def die(message):
    print(f"datasets.py: {message}", file=sys.stderr)
    sys.exit(1)


# --- Paths and the disk cap -------------------------------------------------------------------------------


def inside(path, base):
    path, base = Path(os.path.abspath(path)), Path(os.path.abspath(base))
    return base == path or base in path.parents


def checked_write_path(path):
    """Only build/datasets/ and Tools/analysis-eval/data/ are ever written."""
    if not (inside(path, BUILD) or inside(path, DATA)):
        die(f"refusing to write outside build/datasets and Tools/analysis-eval/data: {path}")
    return Path(path)


def tree_size(base=BUILD):
    total = 0
    for dirpath, _, names in os.walk(base):
        for name in names:
            try:
                total += os.path.getsize(os.path.join(dirpath, name))
            except OSError:
                pass
    return total


class Peak:
    """The most build/datasets/ ever held at once, sampled after every write."""

    def __init__(self, name):
        self.path = BUILD / name / "peak-bytes.txt"
        try:
            self.value = int(self.path.read_text())
        except (OSError, ValueError):
            self.value = 0

    def sample(self):
        self.value = max(self.value, tree_size())
        checked_write_path(self.path).parent.mkdir(parents=True, exist_ok=True)
        self.path.write_text(str(self.value))

    def __str__(self):
        return f"{self.value / 1e9:.2f} GB"


def require_room(extra_bytes, what):
    used = tree_size()
    if used + extra_bytes > CAP_BYTES:
        die(f"{what} needs {extra_bytes / 1e9:.2f} GB and build/datasets already holds {used / 1e9:.2f} GB: over the 6 GB cap")


# --- Network ----------------------------------------------------------------------------------------------


def request(url, headers=None, tries=5):
    last = None
    for attempt in range(tries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, **(headers or {})})
            return urllib.request.urlopen(req, timeout=120)
        except urllib.error.HTTPError as error:
            last = error
            if error.code == 404:
                raise
            wait = 5 * (attempt + 1)
            if error.code == 429:
                wait = int(error.headers.get("Retry-After", "60")) + 1
            time.sleep(wait)
        except (urllib.error.URLError, TimeoutError, ConnectionError) as error:
            last = error
            time.sleep(3 * (attempt + 1))
    raise last


def checksum(path, algorithm):
    digest = hashlib.new(algorithm)
    with open(path, "rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def download(url, dest, algorithm, expected, size, peak=None):
    """Fetches `url` to `dest` unless it's there and matches; verifies the checksum before keeping it."""
    dest = checked_write_path(dest)
    if dest.exists() and dest.stat().st_size == size and checksum(dest, algorithm) == expected:
        return dest
    require_room(size, dest.name)
    dest.parent.mkdir(parents=True, exist_ok=True)
    part = dest.with_name(dest.name + ".part")
    digest = hashlib.new(algorithm)
    with request(url) as response, open(part, "wb") as out:
        while True:
            block = response.read(1 << 20)
            if not block:
                break
            digest.update(block)
            out.write(block)
            if peak and out.tell() % (64 << 20) < (1 << 20):
                peak.sample()
    if digest.hexdigest() != expected:
        part.unlink(missing_ok=True)
        die(f"{dest.name}: {algorithm} {digest.hexdigest()} is not the published {expected}")
    part.rename(dest)
    if peak:
        peak.sample()
    return dest


def zenodo(spec, folder, peak=None):
    return download(ZENODO.format(**spec), BUILD / "labels" / folder / spec["name"], "md5", spec["md5"], spec["size"], peak)


class RangeFile(io.RawIOBase):
    """A remote file as a seekable one, read with HTTP range requests in blocks, so one track can be pulled
    out of a 4 GB zip without fetching the zip."""

    def __init__(self, url, block=8 << 20):
        self.url, self.block, self.pos, self.cache = url, block, 0, (0, b"")
        with request(url, {"Range": "bytes=0-0"}) as response:
            self.size = int(response.headers["Content-Range"].split("/")[1])
        self.bytes_fetched = 0

    def seekable(self):
        return True

    def readable(self):
        return True

    def tell(self):
        return self.pos

    def seek(self, offset, whence=0):
        self.pos = offset if whence == 0 else self.pos + offset if whence == 1 else self.size + offset
        return self.pos

    def read(self, n=-1):
        n = self.size - self.pos if n < 0 else min(n, self.size - self.pos)
        if n <= 0:
            return b""
        start, buf = self.cache
        if not (start <= self.pos and self.pos + n <= start + len(buf)):
            end = min(self.size, self.pos + max(n, self.block))
            with request(self.url, {"Range": f"bytes={self.pos}-{end - 1}"}) as response:
                buf = response.read()
            self.bytes_fetched += len(buf)
            start, self.cache = self.pos, (self.pos, buf)
            time.sleep(0.4)  # Zenodo allows about 130 requests a minute
        out = buf[self.pos - start : self.pos - start + n]
        self.pos += len(out)
        return out


# --- Labels: shared pieces --------------------------------------------------------------------------------


def bucket(salt, key, modulus):
    """A number in 0..<modulus fixed by the salt and the key alone: splits can't depend on any score."""
    return int.from_bytes(hashlib.sha256(f"{salt}/{key}".encode()).digest()[:8], "big") % modulus


def write_labels(set_name, kind, about, tracks):
    """One track a line, in the order given."""
    out = checked_write_path(DATA / set_name / "labels.json")
    out.parent.mkdir(parents=True, exist_ok=True)
    lines = ["{", f' "set": {json.dumps(set_name)},', f' "kind": {json.dumps(kind)},', f' "about": {json.dumps(about, ensure_ascii=False)},', ' "tracks": [']
    for index, track in enumerate(tracks):
        lines.append("  " + json.dumps(track, ensure_ascii=False) + ("," if index + 1 < len(tracks) else ""))
    lines += [" ]", "}"]
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"wrote {len(tracks)} tracks to {out.relative_to(ROOT)}")


def genre_slug(name):
    return re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-") or "unknown"


# --- Labels: giantsteps -----------------------------------------------------------------------------------

KEY_PATTERN = re.compile(r"^([A-G][b#]?) (major|minor)(?: ([a-z-]+))?$")
MODE_SPELLING = {"phryrgian": "phrygian", "phygian": "phrygian", "aeonian": "aeolian"}
# A modal name after major or minor refines the key; these are the ones that agree with the quality.
CONSISTENT_MODES = {"minor": {"aeolian", "phrygian", "dorian", "harmonic", "melodic"}, "major": {"ionian", "mixolydian"}}


def parse_giantsteps_key(text):
    """(key in words, clean) for one GiantSteps+ key string, or (None, False) when it names no key.
    Clean means a single "<tonic> <major|minor>" with at most a modal name that agrees with the quality."""
    text = (text or "").strip()
    if "|" in text:
        first = text.split("|")[0].strip()
        parsed, _ = parse_giantsteps_key(first)
        return parsed, False
    match = KEY_PATTERN.match(text)
    if not match:
        return None, False
    tonic, quality, mode = match.groups()
    mode = MODE_SPELLING.get(mode, mode)
    return f"{tonic} {quality}", mode is None or mode in CONSISTENT_MODES[quality]


def repo_md5(kind):
    """The audio md5s in a GiantSteps repo's md5/ folder, and the commit they came from."""
    with request(GS_REPOS[kind]) as response:
        raw = response.read()
    hashes, commit = {}, None
    with tarfile.open(fileobj=io.BytesIO(raw), mode="r:gz") as archive:
        for member in archive:
            if not member.isfile():
                continue
            top, _, rest = member.name.partition("/")
            commit = commit or top.rsplit("-", 1)[-1]
            if rest.startswith("md5/") and rest.endswith(".md5"):
                hashes[rest[4:-4].removesuffix(".LOFI")] = archive.extractfile(member).read().decode().strip()
    return hashes, commit


def labels_giantsteps():
    plus = zenodo(GS_PLUS, "giantsteps-plus")
    tempo = zenodo(GS_TEMPO, "gs-tempo-v2")
    keys, odd = {}, Counter()
    with zipfile.ZipFile(plus) as archive:
        for info in archive.infolist():
            match = re.fullmatch(r"new_annotations/(\d+)\.json", info.filename)
            if not match:
                continue
            record = json.loads(archive.read(info))
            segments = record.get("key") or []
            if not segments:
                odd["no key"] += 1
                continue
            parsed, clean = parse_giantsteps_key(segments[0])
            if parsed is None:
                odd["unreadable key"] += 1
                continue
            keys[match.group(1)] = (parsed, clean and len(segments) == 1)
            if len(segments) > 1:
                odd["more than one key"] += 1
            elif not clean:
                odd["ambiguous or inconsistent mode"] += 1
    tempi, zero = {}, 0
    with zipfile.ZipFile(tempo) as archive:
        for record_id, record in json.loads(archive.read("gs_new.json"))["data"].items():
            # Three clips are marked no_beat (no notable beat): the authors' own tsv gives them 0.0, though
            # their json still holds a tempo1. They have no tempo here.
            if record["tempo1"] > 0 and not record.get("no_beat"):
                tempi[record_id] = (float(record["tempo1"]), record.get("genre", ""))
            else:
                zero += 1
    key_md5, key_commit = repo_md5("key")
    tempo_md5, tempo_commit = repo_md5("tempo")
    ids = sorted(set(keys) | set(tempi), key=int)
    tracks, md5s = [], {}
    for track_id in ids:
        subgenre = tempi.get(track_id, (0, ""))[1]
        track = {"id": track_id, "artist": "Beatport", "title": f"preview {track_id}" + (f" ({subgenre})" if subgenre else ""), "genre": "dance"}
        track["split"] = "heldout" if bucket(SPLIT_SALT["giantsteps"], track_id, 6) == 0 else "tuning"
        if track_id in tempi:
            track["bpm"] = tempi[track_id][0]
        if track_id in keys:
            track["key"], track["keyConfirmed"] = keys[track_id][0], keys[track_id][1]
        tracks.append(track)
        md5 = tempo_md5.get(track_id) or key_md5.get(track_id)
        if md5:
            md5s[track_id] = md5
    both = len(set(keys) & set(tempi))
    confirmed = sum(1 for t in tracks if t.get("keyConfirmed"))
    about = (
        f"GiantSteps, evaluation only: never trained on, audio never redistributed (data/LICENCES.md). {len(tracks)} Beatport two-minute preview "
        f"clips, {len(keys)} with a key from the GiantSteps+ EDM Key Dataset (Faraldo and Camhi, Zenodo 10.5281/zenodo.4153506, CC BY-SA 4.0; cite "
        f"Faraldo 2017, Tonality Estimation in Electronic Dance Music, PhD thesis, UPF) and {len(tempi)} with a tempo from the crowdsourced "
        f"annotations (Schreiber and Mueller, ISMIR 2018, Zenodo 10.5281/zenodo.3553625, CC BY 4.0 on the record and CC BY-SA 4.0 inside; treated "
        f"as CC BY-SA 4.0), {both} with both. This file is an adaptation of those labels and is CC BY-SA 4.0. The original GitHub labels state "
        f"no licence and are not used. keyConfirmed is true for {confirmed} keys: one segment, one tonic and major or minor, any modal name "
        f"agreeing with it. The others ({sum(odd.values())} keys left out or unconfirmed: {dict(odd)}) are unconfirmed or have no key. The "
        f"record documents no meaning for its 0, 1, 2 confidence levels, so they are not used. bpm is tempo1, the crowd's most salient tempo; "
        f"{zero} clips with none are left without one. GiantSteps+ is described by its authors as focused on problematic Beatport excerpts: it is "
        f"a robustness test, not a sample of dance music. split was assigned before any run: sha256 of '{SPLIT_SALT['giantsteps']}/<id>', "
        f"held out when the first eight bytes mod 6 is 0 (about one in six), whatever the labels say. genre is dance for every clip. Repo "
        f"commits behind the md5 list: key {key_commit}, tempo {tempo_commit}."
    )
    write_labels("giantsteps", "file", about, tracks)
    out = checked_write_path(DATA / "giantsteps" / "audio-md5.json")
    out.write_text(json.dumps({"about": "md5 of each clip's mp3 as published in the datasets' md5/ folders (GiantSteps/giantsteps-key-dataset and giantsteps-tempo-dataset on GitHub). The fetch script checks audio against these.", "md5": md5s}, sort_keys=True, indent=0) + "\n")
    print(f"giantsteps: {len(keys)} key labels ({confirmed} confirmed), {len(tempi)} tempo labels, {both} in both, {len(tracks)} clips")
    print(f"  split: {Counter(t['split'] for t in tracks)}; left out: {dict(odd)}, {zero} without a tempo")


# --- Labels: fma-keys -------------------------------------------------------------------------------------

LICENCE_CODE = re.compile(r"creativecommons\.org/(?:licenses|publicdomain)/([a-z0-9-]+)")
TRAIN_LICENCES = {"by", "zero", "mark"}  # CC BY, CC0, Public Domain Mark: may train the shipped model
EVAL_ONLY_LICENCES = {"by-sa"}  # ShareAlike could reach shipped weights: evaluation only


def licence_code(raw_row):
    match = LICENCE_CODE.search(raw_row["license_url"])
    return match.group(1) if match else None


def key_words(text):
    """FMAK writes "F# Major" and "D# minor"; the harness reads "F# major"."""
    tonic, mode = text.split()
    return f"{tonic} {mode.lower()}"


def read_fma_metadata():
    zip_path = download(FMA_METADATA["url"], BUILD / "fma-metadata" / "fma_metadata.zip", "sha1", FMA_METADATA["sha1"], FMA_METADATA["size"])
    csv.field_size_limit(10**9)
    with zipfile.ZipFile(zip_path) as archive:
        tracks = list(csv.reader(io.TextIOWrapper(archive.open("fma_metadata/tracks.csv"), encoding="utf-8")))
        genres = {r["genre_id"]: r for r in csv.DictReader(io.TextIOWrapper(archive.open("fma_metadata/genres.csv"), encoding="utf-8"))}
        raw = {}
        for row in csv.DictReader(io.TextIOWrapper(archive.open("fma_metadata/raw_tracks.csv"), encoding="utf-8")):
            raw[int(row["track_id"])] = row
    header = [f"{a}.{b}" for a, b in zip(tracks[0], tracks[1])]
    column = {name: i for i, name in enumerate(header)}
    meta = {}
    for row in tracks[3:]:
        if row and row[0]:
            meta[int(row[0])] = {
                "duration": float(row[column["track.duration"]] or 0),
                "genre_top": row[column["track.genre_top"]],
                "genres": row[column["track.genres"]],
            }
    return meta, genres, raw


def fma_genre(meta, genres):
    """FMA's top genre, or the top-level genre of the first listed one when it has none."""
    if meta["genre_top"]:
        return genre_slug(meta["genre_top"])
    ids = re.findall(r"\d+", meta["genres"])
    for genre_id in ids:
        top = genres.get(genre_id, {}).get("top_level")
        if top and top in genres:
            return genre_slug(genres[top]["title"])
    return "unknown"


def labels_fma_keys():
    v2_path = zenodo(FMAKV2, "fmakv2")
    v1_path = zenodo(FMAK_V1, "fmak-v1")
    v2 = {int(r["track_id"]): r["key_and_mode"] for r in csv.DictReader(open(v2_path, encoding="utf-8"))}
    v1 = {int(r["track_id"]): r["key_and_mode"] for r in csv.DictReader(open(v1_path, encoding="utf-8"))}
    meta, genres, raw = read_fma_metadata()

    # Which tracks may be used at all, and for what (data/LICENCES.md).
    usable, rejected = {}, Counter()
    for track_id in sorted(v2):
        row = raw.get(track_id)
        if row is None or track_id not in meta:
            rejected["not in FMA's metadata"] += 1
            continue
        code = licence_code(row)
        if code not in TRAIN_LICENCES | EVAL_ONLY_LICENCES:
            rejected["licence doesn't allow commercial use or is unrecorded"] += 1
        elif not FMA_MIN_SECONDS <= meta[track_id]["duration"] <= FMA_MAX_SECONDS:
            rejected["shorter than 30 s or longer than 14 minutes"] += 1
        else:
            usable[track_id] = code

    # Splits are by artist, so a training artist never appears in an evaluation split. An artist with any
    # CC BY-SA track is evaluation-only, whatever the licence of their other tracks.
    by_artist = defaultdict(list)
    for track_id in usable:
        by_artist[raw[track_id]["artist_id"]].append(track_id)
    salt = SPLIT_SALT["fma-keys"]
    split_of, kept = {}, []
    capped = 0
    for artist, ids in sorted(by_artist.items(), key=lambda item: int(item[0])):
        evaluation_only = any(usable[t] in EVAL_ONLY_LICENCES for t in ids)
        if evaluation_only:
            split = "tuning" if bucket(salt, artist, 2) == 0 else "heldout"
        else:
            share = bucket(salt, artist, 100)
            split = "heldout" if share < 10 else "tuning" if share < 20 else "train"
        ordered = sorted(ids, key=lambda t: bucket(salt + "/track", t, 2**62))
        if split != "train" and len(ordered) > FMA_EVAL_ARTIST_CAP:
            capped += len(ordered) - FMA_EVAL_ARTIST_CAP
            ordered = ordered[:FMA_EVAL_ARTIST_CAP]
        for track_id in ordered:
            split_of[track_id] = split
            kept.append(track_id)
    kept.sort()

    tracks, attribution = [], []
    for track_id in kept:
        row, info = raw[track_id], meta[track_id]
        track = {
            "id": str(track_id), "artist": row["artist_name"], "title": row["track_title"], "genre": fma_genre(info, genres),
            "split": split_of[track_id], "key": key_words(v2[track_id]), "keyConfirmed": v1.get(track_id) == v2[track_id],
            "licence": row["license_title"] or "unrecorded", "licenceCode": usable[track_id],
        }
        tracks.append(track)
        if track["split"] == "train":
            attribution.append(
                {"id": str(track_id), "artist": row["artist_name"], "title": row["track_title"], "licence": row["license_title"],
                 "licenceURL": row["license_url"], "url": row["track_url"] or row["album_url"] or row["artist_url"], "artistURL": row["artist_url"]}
            )
    counts = Counter(t["split"] for t in tracks)
    confirmed = Counter(t["split"] for t in tracks if t["keyConfirmed"])
    artists = {s: len({raw[int(t["id"])]["artist_id"] for t in tracks if t["split"] == s}) for s in counts}
    about = (
        f"FMAKv2 key labels (Kong et al., ISMIR 2024, Zenodo 10.5281/zenodo.12759100, CC BY 4.0; cite Kong et al. STONE, ISMIR 2024 and Wong and "
        f"Hernandez, FMAK, ISMIR-LBD 2023) over the FMA tracks whose own Creative Commons licence allows commercial use (data/LICENCES.md): "
        f"{len(tracks)} of FMAK's {len(v2)} tracks. CC BY, CC0 and public-domain tracks may train the shipped model; CC BY-SA tracks are "
        f"evaluation only and never in train. keyConfirmed is true where FMAK v1 and v2 agree (v2 changed about 200 labels the FMAK authors did "
        f"not verify). split was assigned before any run and is by artist, so no artist spans splits: an artist with any CC BY-SA track is "
        f"evaluation-only and goes to tuning or held-out by sha256 of '{salt}/<artist id>' mod 2; the others go to held-out (mod 100 under 10), "
        f"tuning (10 to 19) or train. Tuning and held-out keep at most {FMA_EVAL_ARTIST_CAP} tracks per artist (the {capped} dropped are never "
        f"fetched; chosen by hash of the track id), because a few netlabel artists have dozens of tracks and would be a third of a split. Train has "
        f"no cap. Counts: {dict(counts)} tracks, {dict(confirmed)} confirmed keys, {artists} artists. Dropped: {dict(rejected)}. genre is FMA's "
        f"top genre, or the top-level genre of the first listed one; there is no tempo label. Audio is full-length from FMAK's Zenodo record "
        f"10.5281/zenodo.10719860, read one track at a time out of its zips."
    )
    write_labels("fma-keys", "file", about, tracks)
    out = checked_write_path(DATA / "fma-keys" / "attribution.json")
    out.write_text(
        json.dumps(
            {
                "about": "Every track in fma-keys' train split, which trains the shipped key model: artist, title, licence and where to find them, as CC BY asks (data/LICENCES.md). Metadata from the Free Music Archive dataset (Defferrard et al., ISMIR 2017, CC BY 4.0). Regenerated by `datasets.py labels fma-keys`.",
                "licences": dict(Counter(a["licence"] for a in attribution)),
                "tracks": attribution,
            },
            ensure_ascii=False, indent=1,
        ) + "\n",
        encoding="utf-8",
    )
    print(f"fma-keys: {len(tracks)} tracks {dict(counts)}, confirmed {dict(confirmed)}, artists {artists}; {capped} over the artist cap; rejected {dict(rejected)}")


# --- Fetching audio, one batch at a time ------------------------------------------------------------------


# A second reading of the same audio, taken while it is on disk: giantsteps' first 30 seconds through the clip
# pipeline, to measure tempo and key at preview length beside the whole-file numbers.
EXTRA_CACHES = {"giantsteps": [("features-clip30.jsonl", ["--pipeline", "clip", "--clip-seconds", "30"])]}


def feature_ids(set_name, cache="features.jsonl"):
    path = DATA / set_name / cache
    if not path.exists():
        return set()
    return {json.loads(line)["id"] for line in path.read_text().splitlines() if line.strip()}


def cached_everywhere(set_name):
    """Ids with a line in the set's main cache and in every extra cache."""
    ids = feature_ids(set_name)
    for cache, _ in EXTRA_CACHES.get(set_name, []):
        ids &= feature_ids(set_name, cache)
    return ids


def load_labels(set_name):
    path = DATA / set_name / "labels.json"
    if not path.exists():
        die(f"no labels for {set_name}: run `labels {set_name}` first")
    return json.loads(path.read_text(encoding="utf-8"))["tracks"]


def verified_write(dest, chunks, md5=None):
    dest = checked_write_path(dest)
    digest = hashlib.md5()
    with open(dest, "wb") as out:
        for chunk in chunks:
            digest.update(chunk)
            out.write(chunk)
    if md5 and digest.hexdigest() != md5:
        dest.unlink(missing_ok=True)
        return False
    return True


class GiantStepsSource:
    """Key clips from Zenodo's audio.zip (one 856 MB file, checksummed as a whole), tempo-only clips from the
    authors' own server one by one, each against the md5 their repo publishes."""

    def __init__(self, peak):
        self.peak = peak
        self.md5 = json.loads((DATA / "giantsteps" / "audio-md5.json").read_text())["md5"]
        self.zip = None
        self.members = {}
        self.mismatches = []

    def prepare(self, todo):
        key_ids = {t["id"] for t in todo if "key" in t}
        if key_ids:
            path = download(ZENODO.format(**GS_PLUS_AUDIO), BUILD / "giantsteps" / "audio.zip", "md5", GS_PLUS_AUDIO["md5"], GS_PLUS_AUDIO["size"], self.peak)
            self.zip = zipfile.ZipFile(path)
            for info in self.zip.infolist():
                # Zenodo's zip names a clip "audio/<id> <artist> - <title>.mp3"; the authors' server "<id>.LOFI.mp3".
                match = re.fullmatch(r"(?:.*/)?(\d+)(?:\.LOFI\.mp3| [^/]*\.mp3)", info.filename)
                if match:
                    self.members[match.group(1)] = info

    def order(self, todo):
        # Clips Zenodo's zip holds first, so the zip can go as soon as they're done.
        return sorted(todo, key=lambda t: (t["id"] not in self.members, int(t["id"])))

    def fetch(self, track, audio_dir):
        track_id, dest = track["id"], audio_dir / f"{track['id']}.mp3"
        if track_id in self.members:
            with self.zip.open(self.members[track_id]) as handle:
                data = handle.read()
            dest = checked_write_path(dest)
            dest.write_bytes(data)
            expected = self.md5.get(track_id)
            if expected and hashlib.md5(data).hexdigest() != expected:
                self.mismatches.append(track_id)  # noted, not fatal: the zip's own checksum held
            return True
        expected = self.md5.get(track_id)
        for template in GS_CLIP_HOSTS:
            try:
                with request(template.format(id=track_id)) as response:
                    if verified_write(dest, iter(lambda: response.read(1 << 20), b""), expected):
                        return True
            except urllib.error.HTTPError:
                pass
            time.sleep(0.3)
        return False

    def finish(self, keep=False):
        if self.zip:
            self.zip.close()
            if keep:
                print("kept audio.zip (a trial run); the next full run deletes it")
            else:
                (BUILD / "giantsteps" / "audio.zip").unlink(missing_ok=True)
                print("deleted audio.zip")


class FmaSource:
    """Single tracks out of FMAK's Zenodo zips, by HTTP range requests: the central directory, then the one
    member. No archive is ever fetched whole."""

    def __init__(self, peak):
        self.peak = peak
        self.zips = {}
        self.fetched = 0

    def prepare(self, todo):
        pass

    def order(self, todo):
        return sorted(todo, key=lambda t: int(t["id"]))

    def archive(self, track_id):
        prefix = int(track_id) // 1000
        name = next(n for n in FMAK_ZIPS if int(n[:3]) <= prefix <= int(n[4:]))
        if name not in self.zips:
            remote = RangeFile(ZENODO.format(record=FMAK_AUDIO_RECORD, name=f"{name}.zip"))
            self.zips[name] = (zipfile.ZipFile(remote), remote)
        return self.zips[name]

    def fetch(self, track, audio_dir):
        track_id = int(track["id"])
        member = f"{track_id // 1000:03d}/{track_id:06d}.mp3"
        for attempt in range(3):
            try:
                archive, remote = self.archive(track_id)
                before = remote.bytes_fetched
                # Reading to the end checks the member's CRC.
                with archive.open(member) as handle:
                    ok = verified_write(audio_dir / f"{track_id}.mp3", iter(lambda: handle.read(1 << 20), b""))
                self.fetched += remote.bytes_fetched - before
                return ok
            except (KeyError, zipfile.BadZipFile) as error:
                print(f"  {member}: {error}", file=sys.stderr)
                return False
            except (urllib.error.URLError, TimeoutError, ConnectionError):
                self.zips.clear()
                time.sleep(5 * (attempt + 1))
        return False

    def finish(self, keep=False):
        print(f"read {self.fetched / 1e9:.2f} GB of FMAK audio over the network")


def run_batch(evaluator, set_name, audio_dir, ids):
    """The whole-file pass, then the set's extra passes, over the same audio. Returns the failure lines."""
    seconds = 180 + 40 * len(ids)
    passes = [("features.jsonl", ["--pipeline", "file"])] + EXTRA_CACHES.get(set_name, [])
    failures = []
    for cache, options in passes:
        command = [str(TIME_LIMIT), str(seconds), str(evaluator), "features", str(audio_dir), "--set", set_name, *options, "--cache", cache, "--merge"]
        result = subprocess.run(command, capture_output=True, text=True)
        if result.returncode not in (0, 2):
            die(f"analysis-eval features exited {result.returncode}:\n{result.stderr[-2000:]}")
        failures += [f"{line} [{cache}]" for line in result.stderr.splitlines() if line.startswith("failed:")]
    return failures


def fetch(set_name, evaluator, batch, limit):
    evaluator = Path(evaluator).resolve()
    if not evaluator.exists():
        die(f"{evaluator} doesn't exist; build it: swift build -c release --package-path Tools/analysis-eval --scratch-path build/analysis-eval-release")
    labels = load_labels(set_name)
    have = cached_everywhere(set_name)
    todo = [t for t in labels if t["id"] not in have]
    if limit:
        todo = todo[:limit]
    print(f"{set_name}: {len(labels)} labelled, {len(have)} already have features, {len(todo)} to fetch")
    if not todo:
        return
    peak = Peak(set_name)
    source = GiantStepsSource(peak) if set_name == "giantsteps" else FmaSource(peak)
    source.prepare(todo)
    todo = source.order(todo)
    audio_dir = checked_write_path(BUILD / set_name / "audio")
    audio_dir.mkdir(parents=True, exist_ok=True)
    for stale in audio_dir.iterdir():
        stale.unlink()
    failed_log = checked_write_path(BUILD / set_name / "failed.txt")
    started = time.time()
    done = 0
    for start in range(0, len(todo), batch):
        chunk = todo[start : start + batch]
        got = []
        for track in chunk:
            require_room(40_000_000, f"track {track['id']}")
            if source.fetch(track, audio_dir):
                got.append(track["id"])
            else:
                with open(failed_log, "a") as log:
                    log.write(f"{track['id']}\tfetch\n")
            peak.sample()
        failures = run_batch(evaluator, set_name, audio_dir, got) if got else []
        written = cached_everywhere(set_name)
        for track_id in got:
            for path in audio_dir.glob(f"{track_id}.*"):
                path.unlink()
        missing = [i for i in got if i not in written]
        with open(failed_log, "a") as log:
            for line in failures:
                log.write(line + "\n")
            for track_id in missing:
                log.write(f"{track_id}\tno features line\n")
        done += len(chunk)
        print(f"  {done}/{len(todo)}  features {len(written)}  failed {len(failures) + len(missing)}  disk {tree_size() / 1e9:.2f} GB  peak {peak}  {time.time() - started:.0f}s", flush=True)
    source.finish(keep=bool(limit))
    for leftover in audio_dir.iterdir():
        leftover.unlink()
    audio_dir.rmdir()
    print(f"done. peak build/datasets {peak}. Failures, if any, are in {failed_log.relative_to(ROOT)}")
    if isinstance(source, GiantStepsSource) and source.mismatches:
        print(f"note: {len(source.mismatches)} clips from Zenodo's zip differ from the md5 their repo publishes: {source.mismatches[:5]}")


def prune(set_name):
    """Removes labelled tracks that have no features line (unreadable audio), from labels.json. Splits of the
    others don't move."""
    path = DATA / set_name / "labels.json"
    document = json.loads(path.read_text(encoding="utf-8"))
    have = feature_ids(set_name)  # the whole-file cache decides what is scored
    gone = [t for t in document["tracks"] if t["id"] not in have]
    kept = [t for t in document["tracks"] if t["id"] in have]
    if not gone:
        print("nothing to prune")
        return
    note = f" {len(gone)} labelled tracks whose audio couldn't be fetched or read were removed after the first fetch and before any score (ids {', '.join(t['id'] for t in gone)}); no other track's split moved."
    write_labels(set_name, document["kind"], document["about"] + note, kept)


def status():
    print(f"build/datasets holds {tree_size() / 1e9:.2f} GB (cap {CAP_BYTES / 1e9:.0f} GB)")
    for set_name in ("giantsteps", "fma-keys"):
        peak_file = BUILD / set_name / "peak-bytes.txt"
        peak = f", peak {int(peak_file.read_text()) / 1e9:.2f} GB" if peak_file.exists() else ""
        labels = DATA / set_name / "labels.json"
        count = len(json.loads(labels.read_text())["tracks"]) if labels.exists() else 0
        print(f"{set_name}: {count} labelled, {len(feature_ids(set_name))} with features{peak}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)
    labels = sub.add_parser("labels", help="download the label files, write data/<set>/labels.json")
    labels.add_argument("set", choices=["giantsteps", "fma-keys"])
    fetch_parser = sub.add_parser("fetch", help="fetch audio in batches, cache features, delete the audio")
    fetch_parser.add_argument("set", choices=["giantsteps", "fma-keys"])
    fetch_parser.add_argument("--eval", required=True, help="the release analysis-eval binary")
    fetch_parser.add_argument("--batch", type=int, default=None)
    fetch_parser.add_argument("--limit", type=int, default=0, help="stop after this many tracks (for a trial run)")
    prune_parser = sub.add_parser("prune", help="drop labelled tracks that have no features")
    prune_parser.add_argument("set", choices=["giantsteps", "fma-keys"])
    sub.add_parser("status")
    args = parser.parse_args()
    if args.command == "labels":
        labels_giantsteps() if args.set == "giantsteps" else labels_fma_keys()
    elif args.command == "fetch":
        fetch(args.set, args.eval, args.batch or (40 if args.set == "giantsteps" else 12), args.limit)
    elif args.command == "prune":
        prune(args.set)
    else:
        status()


if __name__ == "__main__":
    main()
