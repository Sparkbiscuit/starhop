/* Key and tempo from StarhopCore's MixCheckFactors, Camelot.keyRelation and
   MixCheck.Prepared.check. User-picked keys are certain; key lock is on.
   Keep this file buildless so the same code runs from file:// and in Node. */
(function (root) {
  "use strict";

  const PITCH_RIDE_LIMIT = 13.5;
  const MAX_PITCH = 6;
  const BASE_KEY_SCORES = Object.freeze({
    same: 1, up1: 0.9, down1: 0.9, relative: 0.9, boost2: 0.7,
    diagonal: 0.7, lift7: 0.6, drop2: 0.5, drop7: 0.5, clash: 0.2
  });
  // Musical spellings from Camelot.swift, in wheel order, minor then major.
  const NAMES = [
    ["G♯", "E♭", "B♭", "F", "C", "G", "D", "A", "E", "B", "F♯", "C♯"],
    ["B", "F♯", "D♭", "A♭", "E♭", "B♭", "F", "C", "G", "D", "A", "E"]
  ];
  const KEYS = Object.freeze(["A", "B"].flatMap((letter, ring) =>
    Array.from({ length: 12 }, (_, i) => Object.freeze({
      code: `${i + 1}${letter}`, number: i + 1, letter,
      name: `${NAMES[ring][i]} ${ring === 0 ? "minor" : "major"}`
    }))
  ));

  function parseKey(code) {
    return KEYS.find(key => key.code === code) || null;
  }

  function keyRelation(from, to) {
    const a = parseKey(from), b = parseKey(to);
    if (!a || !b) return "unknown";
    const d = (b.number - a.number + 12) % 12;
    if (a.letter === b.letter) {
      return ({ 0: "same", 1: "up1", 11: "down1", 2: "boost2",
        10: "drop2", 7: "lift7", 5: "drop7" })[d] || "clash";
    }
    if (d === 0) return "relative";
    if ((a.letter === "A" && d === 1) || (a.letter === "B" && d === 11)) return "diagonal";
    return "clash";
  }

  function baseKeyScore(relation) {
    return BASE_KEY_SCORES[relation] ?? null;
  }

  function transpose(code, semitones) {
    const key = parseKey(code);
    if (!key) return null;
    if (!Number.isFinite(semitones)) return code;
    // One semitone is seven clockwise steps. Round as Camelot.transpose does.
    const number = ((key.number - 1 + 7 * (Math.round(semitones) % 12)) % 12 + 12) % 12 + 1;
    return `${number}${key.letter}`;
  }

  function keyFactor(from, to) {
    const relation = keyRelation(from, to);
    let score = baseKeyScore(relation);
    if (score === null) return null;
    let shift = 0;
    // Order and epsilon matter: a shift never wins a tie.
    for (const s of [-1, 1, -2, 2]) {
      const candidate = baseKeyScore(keyRelation(from, transpose(to, s))) - 0.1 * Math.abs(s);
      if (candidate > score + 1e-9) {
        score = candidate;
        shift = s;
      }
    }
    return { from, to, relation, shift, score, shiftedTo: transpose(to, shift) };
  }

  function tempoScore(pitch) {
    if (!Number.isFinite(pitch)) return 0;
    const p = Math.abs(pitch);
    if (p <= 2) return 1;
    if (p <= 4) return 1 - 0.4 * (p - 2) / 2;
    if (p < 16) return 0.6 * (16 - p) / 12;
    return 0;
  }

  function tempo(fromBPM, toBPM, maxPitch = MAX_PITCH) {
    if (!Number.isFinite(fromBPM) || !Number.isFinite(toBPM) || fromBPM <= 0 || toBPM <= 0) return null;
    let best = null;
    for (const multiplier of [1, 2, 0.5]) {
      const percent = (toBPM * multiplier / fromBPM - 1) * 100;
      const pitch = Math.abs(percent);
      const score = tempoScore(pitch) * (multiplier === 1 ? 1 : 0.9);
      const candidate = { fromBPM, toBPM, multiplier, percent, pitch, score,
        isOverMaxPitch: pitch > maxPitch + 1e-9 };
      if (!best || score > best.score + 1e-12 ||
          (Math.abs(score - best.score) <= 1e-12 && pitch < best.pitch - 1e-12)) best = candidate;
    }
    return best;
  }

  function bandForScore(score) {
    if (score >= 0.75) return "shouldWork";
    if (score >= 0.5) return "needsTrick";
    if (score >= 0.3) return "hard";
    return "unlikely";
  }

  const BAND_ORDER = ["shouldWork", "needsTrick", "worthATry", "hard", "unlikely"];

  function check(fromKey, toKey, fromBPM, toBPM, maxPitch = MAX_PITCH) {
    const key = keyFactor(fromKey, toKey);
    const time = tempo(fromBPM, toBPM, maxPitch);
    if (!key && !time) return { band: "unknown", score: null, trick: null, lead: null, key, tempo: time };
    // Only key remains in the weighted mean; missing library factors drop out.
    const mean = key ? (0.45 * key.score) / 0.45 : 1;
    const score = Math.min(1, Math.max(0, (time?.score ?? 1) * mean));
    let band = bandForScore(score), ridesPitch = false;
    if (time && time.pitch > 2 && time.pitch <= PITCH_RIDE_LIMIT) {
      const rest = BAND_ORDER[Math.max(BAND_ORDER.indexOf(bandForScore(mean)), 1)];
      if (BAND_ORDER.indexOf(rest) < BAND_ORDER.indexOf(band)) {
        band = rest;
        ridesPitch = rest === "needsTrick";
      }
    }
    if (band === "shouldWork" && (time?.isOverMaxPitch || key?.shift)) band = "needsTrick";
    let trick = null, lead = null;
    if (band === "needsTrick") {
      if (time?.isOverMaxPitch || ridesPitch) {
        trick = "pitch"; lead = "tempo";
      } else if (key?.shift) {
        trick = "keyShift"; lead = "keyShift";
      } else {
        let weakest = Infinity;
        if (time && time.pitch > 2) {
          weakest = time.score; trick = "pitch"; lead = "tempo";
        }
        const base = key && baseKeyScore(key.relation);
        if (key && base < 0.6 && base < weakest) { trick = "cut"; lead = "key"; }
        if (!trick) { band = "worthATry"; lead = key && key.score < 1 ? "key" : null; }
      }
    }
    return { band, score, trick, lead, key, tempo: time };
  }

  function percentText(percent) {
    const pitch = Math.abs(percent);
    const sign = percent > 0.05 ? "+" : percent < -0.05 ? "−" : "±";
    const digits = pitch < 10 ? 1 : 0;
    // Foundation's number format uses ties to even, rather than toFixed's rounding.
    const number = new Intl.NumberFormat("en-US", {
      minimumFractionDigits: digits, maximumFractionDigits: digits,
      useGrouping: false, roundingMode: "halfEven"
    }).format(pitch);
    return `${sign}${number}%`;
  }

  function shiftText(shift) {
    if (!shift) return "";
    return `works if you pitch song B ${shift < 0 ? "down" : "up"} ${Math.abs(shift) === 1 ? "a semitone" : "two semitones"}`;
  }

  function relationText(from, to) {
    const relation = keyRelation(from, to);
    return ({
      same: "Same key: an easy place to start",
      up1: "One step clockwise: a classic move",
      down1: "One step anticlockwise: a classic move",
      relative: `Same number, other letter: ${parseKey(from)?.letter === "A" ? "minor to major" : "major to minor"}`,
      boost2: "Two steps clockwise: up a whole step",
      drop2: "Two steps anticlockwise: down a whole step",
      lift7: "Seven steps clockwise: up a semitone",
      drop7: "Seven steps anticlockwise: down a semitone",
      diagonal: "One step, other letter: a diagonal move",
      clash: "Clash: these keys are far apart",
      unknown: "Pick both keys to check the move"
    })[relation];
  }

  function bandText(result) {
    if (result.band === "needsTrick") return ({
      pitch: "Needs a trick: ride the pitch", keyShift: "Needs a trick: a key shift", cut: "Needs a trick: a cut"
    })[result.trick];
    return ({ shouldWork: "Should work", worthATry: "Worth a try", hard: "Hard", unlikely: "Unlikely",
      unknown: "Pick two songs to check" })[result.band];
  }

  const api = Object.freeze({ KEYS, PITCH_RIDE_LIMIT, MAX_PITCH, parseKey, keyRelation, baseKeyScore,
    transpose, keyFactor, tempoScore, tempo, bandForScore, check, percentText, shiftText, relationText, bandText });
  if (typeof module !== "undefined" && module.exports) module.exports = api;
  else root.StarhopMix = api;
})(globalThis);
