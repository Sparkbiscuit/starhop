/* The shared page (docs/design/share-links.md). A set or a path travels inside its link, after the #, so it never
   reaches a server. This reads location.hash and nothing else, and sends nothing anywhere: no requests, no storage,
   no measuring. The link is v1. then the JSON, deflated (raw DEFLATE, no header) and base64url without padding. */
(function () {
  "use strict";
  var main = document.getElementById("main");
  if (!main) return;
  var nameEl = main.querySelector(".share-name");
  var summaryEl = main.querySelector(".share-summary");
  var rowsEl = main.querySelector(".share-rows");
  var lineEl = main.querySelector(".share-line");
  var canvas = main.querySelector(".share-canvas");

  // The app's key colours on the night (StarhopCore's KeyPaletteTable, darkA and darkB), as starmap.json has them.
  var KEYS = {
    "1A": "#0bc7a6", "2A": "#68c36d", "3A": "#a8b532", "4A": "#d6a20a", "5A": "#f28e42", "6A": "#fb817a",
    "7A": "#f37fb0", "8A": "#da87de", "9A": "#b296ff", "10A": "#81a8ff", "11A": "#22b8fb", "12A": "#0dc1d0",
    "1B": "#71e6c9", "2B": "#9de29f", "3B": "#cbd77d", "4B": "#f0c871", "5B": "#febe92", "6B": "#ffbab3",
    "7B": "#ffb5d1", "8B": "#f4b4f7", "9B": "#d1c4fe", "10B": "#b6ceff", "11B": "#95d7ff", "12B": "#61e3f1"
  };
  var UNKNOWN = "#a5abb8";
  var LISTED = 12;
  // Anyone can send a link, so bound what it may take: the fragment, the JSON it inflates to, and its songs.
  var MAX_FRAGMENT = 64 * 1024, MAX_JSON = 1024 * 1024, MAX_SONGS = 500, MAX_TEXT = 300;
  // The places travel as 0 to 1 across and down the card's map band, and "r" is that band's height over its width.
  // The page puts the places back in a band of that shape (16:9, r 0.5625, when a link has none), then frames the
  // stars into the 4:3 box with 6% at every side without stretching them. A short path stops at 1.5 times the
  // band's own scale instead of filling the box.
  var BAND_RATIO = 0.5625, ASPECT = 4 / 3, INSET = 0.06, ZOOM_CAP = 1.5;

  function isObject(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value);
  }

  function text(value) {
    if (typeof value !== "string") return "";
    var trimmed = value.trim();
    var cut = trimmed.length > MAX_TEXT ? trimmed.slice(0, MAX_TEXT) : trimmed;
    // The app also caps every string at 1,024 UTF-8 bytes, at a character boundary (SharedSelection's cut).
    var bytes = new TextEncoder();
    while (cut.length && bytes.encode(cut).length > 1024) cut = Array.from(cut).slice(0, -1).join("");
    return cut;
  }

  function bytesFrom(payload) {
    if (!payload || payload.length > MAX_FRAGMENT || !/^[A-Za-z0-9_-]+$/.test(payload) || payload.length % 4 === 1) {
      return null;
    }
    var base64 = payload.replace(/-/g, "+").replace(/_/g, "/");
    base64 += "===".slice(0, (4 - base64.length % 4) % 4);
    var binary;
    try { binary = window.atob(base64); } catch (error) { return null; }
    var bytes = new Uint8Array(binary.length);
    for (var i = 0; i < binary.length; i += 1) bytes[i] = binary.charCodeAt(i);
    return bytes;
  }

  async function inflate(bytes) {
    var stream = new Blob([bytes]).stream().pipeThrough(new DecompressionStream("deflate-raw"));
    var reader = stream.getReader();
    var chunks = [], size = 0;
    for (;;) {
      var part = await reader.read();
      if (part.done) break;
      size += part.value.length;
      if (size > MAX_JSON) {
        reader.cancel();
        throw new Error("too large");
      }
      chunks.push(part.value);
    }
    var all = new Uint8Array(size), at = 0;
    chunks.forEach(function (chunk) { all.set(chunk, at); at += chunk.length; });
    return new TextDecoder("utf-8", { fatal: true }).decode(all);
  }

  // The JSON's own shape (k, n, s, l, m), kept to what the page shows. Anything malformed in a required field makes
  // the link broken; a malformed optional one (a key, a BPM, an Apple Music ID, a link) is left out.
  function read(value) {
    if (!isObject(value) || (value.k !== "set" && value.k !== "path")) return null;
    if (!Array.isArray(value.s) || !value.s.length || value.s.length > MAX_SONGS) return null;
    var songs = [];
    for (var i = 0; i < value.s.length; i += 1) {
      var song = value.s[i];
      if (!isObject(song) || !text(song.t)) return null;
      var p = song.p;
      if (!Array.isArray(p) || p.length !== 2 || !p.every(function (n) { return typeof n === "number" && isFinite(n); })) {
        return null;
      }
      songs.push({
        title: text(song.t),
        key: typeof song.k === "string" && KEYS[song.k] ? song.k : null,
        bpm: typeof song.b === "number" && isFinite(song.b) && song.b > 0 && song.b < 1000 ? song.b : null,
        am: typeof song.am === "string" && /^[0-9]{1,20}$/.test(song.am) ? song.am : null,
        place: { x: Math.min(1, Math.max(0, p[0])), y: Math.min(1, Math.max(0, p[1])) }
      });
    }
    var links = [], seen = new Set();
    (Array.isArray(value.l) ? value.l : []).forEach(function (link) {
      if (!Array.isArray(link) || link.length < 2) return;
      var from = link[0], to = link[1];
      if (!Number.isInteger(from) || !Number.isInteger(to) || from === to) return;
      if (from < 0 || to < 0 || from >= songs.length || to >= songs.length) return;
      var id = Math.min(from, to) + ":" + Math.max(from, to);
      if (seen.has(id)) return;
      seen.add(id);
      links.push([from, to]);
    });
    // The app reads more than 300 distinct links, or more than 10,000 songs past the hundred, as a broken link.
    if (links.length > 300) return null;
    if (typeof value.m === "number" && value.m > 10000) return null;
    var first = songs[0].title, last = songs[songs.length - 1].title;
    var name = text(value.n) || (value.k === "path" ? first + " to " + last : "Untitled Set");
    var more = Number.isInteger(value.m) && value.m > 0 ? value.m : 0;
    var ratio = typeof value.r === "number" && isFinite(value.r) && value.r >= 0.1 && value.r <= 4 ? value.r : BAND_RATIO;
    return { kind: value.k, name: name, songs: songs, links: links, more: more, ratio: ratio };
  }

  // What a fragment holds: a set or path, a link from a newer Starhop, or nothing readable.
  async function decode(fragment) {
    var match = /^v([0-9]+)\.(.*)$/.exec(fragment);
    if (!match) return { state: "broken" };
    var version = parseInt(match[1], 10);
    if (version > 1) return { state: "newer" };
    if (version !== 1) return { state: "broken" };
    var bytes = bytesFrom(match[2]);
    if (!bytes) return { state: "broken" };
    try {
      var shared = read(JSON.parse(await inflate(bytes)));
      return shared ? { state: "shared", shared: shared } : { state: "broken" };
    } catch (error) {
      return { state: "broken" };
    }
  }

  // The card's own words: "4 mixes, 127 to 124 BPM" for a path, first song to last; "12 songs, 115 to 130 BPM" for
  // a set, lowest to highest, or "12 songs, 124 BPM". With a tempo unknown the BPM part is left out.
  function summary(shared) {
    var count = shared.songs.length + shared.more;
    var tempos = shared.songs.map(function (song) { return song.bpm === null ? null : Math.round(song.bpm); });
    var known = !shared.more && tempos.every(function (bpm) { return bpm !== null; });
    if (shared.kind === "path") {
      var mixes = Math.max(0, count - 1);
      var words = mixes === 1 ? "1 mix" : mixes + " mixes";
      return known ? words + ", " + tempos[0] + " to " + tempos[tempos.length - 1] + " BPM" : words;
    }
    var songs = count === 1 ? "1 song" : count + " songs";
    if (!known) return songs;
    var low = Math.min.apply(null, tempos), high = Math.max.apply(null, tempos);
    return low === high ? songs + ", " + low + " BPM" : songs + ", " + low + " to " + high + " BPM";
  }

  function chartFor(shared) {
    // In band heights: the band is 1 / r wide.
    var band = 1 / shared.ratio;
    var points = shared.songs.map(function (song) { return { x: song.place.x * band, y: song.place.y }; });
    var xs = points.map(function (p) { return p.x; }), ys = points.map(function (p) { return p.y; });
    var minX = Math.min.apply(null, xs), maxX = Math.max.apply(null, xs);
    var minY = Math.min.apply(null, ys), maxY = Math.max.apply(null, ys);
    // In box widths: the room inside the 6% frame, and the scale that frames the stars into it.
    var roomX = 1 - 2 * INSET, roomY = (1 - 2 * INSET) / ASPECT;
    var fit = Math.min(maxX > minX ? roomX / (maxX - minX) : Infinity, maxY > minY ? roomY / (maxY - minY) : Infinity);
    var scale = Math.min(fit, ZOOM_CAP * Math.min(roomX / band, roomY));
    var cx = (minX + maxX) / 2, cy = (minY + maxY) / 2;
    return {
      aspect: ASPECT,
      stars: shared.songs.map(function (song, i) {
        return {
          id: "s" + i, title: song.title, key: song.key, color: song.key ? KEYS[song.key] : UNKNOWN,
          position: { x: 0.5 + (points[i].x - cx) * scale, y: 0.5 + (points[i].y - cy) * scale * ASPECT }
        };
      }),
      links: shared.links.map(function (link) { return { from: "s" + link[0], to: "s" + link[1] }; })
    };
  }

  function element(tag, className, content) {
    var node = document.createElement(tag);
    if (className) node.className = className;
    if (content !== undefined) node.textContent = content;
    return node;
  }

  function showName(shared) {
    nameEl.textContent = "";
    var first = shared.songs[0].title, last = shared.songs[shared.songs.length - 1].title;
    // A path breaks after " to ", so the destination reads whole when the name takes two lines.
    if (shared.kind === "path" && shared.songs.length > 1 && shared.name === first + " to " + last) {
      nameEl.appendChild(element("span", "share-part", first + " to"));
      nameEl.appendChild(document.createTextNode(" "));
      nameEl.appendChild(element("span", "share-part", last));
    } else {
      nameEl.textContent = shared.name;
    }
  }

  function row(song) {
    var node = song.am ? element("a", "share-row") : element("div", "share-row");
    if (song.am) node.href = "https://music.apple.com/song/" + song.am;
    var key;
    if (song.key) {
      key = element("span", "share-key", song.key);
      key.style.color = KEYS[song.key];
    } else {
      // The app's unknown-key mark.
      key = element("span", "share-key share-key--unknown");
      key.appendChild(element("span", "", "\u2013")).setAttribute("aria-hidden", "true");
      key.appendChild(element("span", "sr-only", "Key unknown"));
    }
    node.appendChild(key);
    node.appendChild(element("span", "share-title", song.title));
    var bpm = element("span", "share-bpm");
    if (song.bpm !== null) {
      bpm.textContent = String(Math.round(song.bpm));
      bpm.appendChild(element("span", "sr-only", " BPM"));
    }
    node.appendChild(bpm);
    var item = element("li");
    item.appendChild(node);
    return item;
  }

  function showShared(shared) {
    showName(shared);
    summaryEl.textContent = summary(shared);
    rowsEl.textContent = "";
    var listed = shared.songs.slice(0, LISTED);
    listed.forEach(function (song) { rowsEl.appendChild(row(song)); });
    var remaining = shared.songs.length + shared.more - listed.length;
    if (remaining > 0) rowsEl.appendChild(element("li", "share-more", "and " + remaining + " more"));
    lineEl.textContent = "Open this in Starhop to add it to your library.";
    main.dataset.state = "shared";
    if (canvas && window.StarMap) window.StarMap.draw(canvas, chartFor(shared));
  }

  function showMessage(state, title, line) {
    nameEl.textContent = title;
    summaryEl.textContent = "";
    rowsEl.textContent = "";
    lineEl.textContent = line || "";
    main.dataset.state = state;
  }

  var run = 0;
  async function show() {
    var mine = ++run;
    var fragment = window.location.hash.replace(/^#/, "").trim();
    var result = fragment ? await decode(fragment) : { state: "broken" };
    if (mine !== run) return;
    if (result.state === "shared") {
      showShared(result.shared);
    } else if (result.state === "newer") {
      showMessage("newer", "This link is from a newer Starhop.");
    } else {
      showMessage("broken", "This link didn’t come through whole.",
        "Ask for it again, or download Starhop and make your own.");
    }
  }

  main.dataset.state = "loading";
  show();
  window.addEventListener("hashchange", show);
})();
