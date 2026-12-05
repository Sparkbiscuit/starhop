// Run with: node site/mix/test.mjs. No packages or build step needed.
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
import vm from "node:vm";
const require = createRequire(import.meta.url);
const mix = require("./mix-check.js");
let checks = 0;
const equal = (actual, expected, label) => { assert.equal(actual, expected, label); checks++; };
const near = (actual, expected, label) => {
  assert.ok(Math.abs(actual - expected) <= 1e-12, `${label}: ${actual} != ${expected}`); checks++;
};

// MixCheckTests.tempoTable, including the sign symmetry in tempoScore.
for (const [pitch, score] of [
  [0, 1], [1, 1], [2, 1], [3, 0.8], [4, 0.6], [5, 0.55], [6, 0.5],
  [8, 0.4], [10, 0.3], [12, 0.2], [13, 0.15], [16, 0], [20, 0], [50, 0]
]) {
  near(mix.tempoScore(pitch), score, `${pitch}%`);
  near(mix.tempoScore(-pitch), score, `negative ${pitch}%`);
}
for (const invalid of [NaN, Infinity, -Infinity]) equal(mix.tempoScore(invalid), 0);

// MixCheckTests.tempoMultiples and maxPitch.
for (const [a, b, multiplier, score] of [[126, 128, 1, 1], [128, 64, 2, 0.9], [64, 128, 0.5, 0.9], [100, 102.5, 1, 0.9]]) {
  const time = mix.tempo(a, b);
  equal(time.multiplier, multiplier);
  near(time.score, score, `${a} to ${b}`);
  near(time.percent, (b * multiplier / a - 1) * 100, "signed tempo percent");
}
for (const invalid of [null, undefined, 0, -1, NaN, Infinity, "120"]) {
  equal(mix.tempo(invalid, 120), null);
  equal(mix.tempo(120, invalid), null);
}
equal(mix.tempo(120, 127.5).isOverMaxPitch, true);
equal(mix.tempo(120, 127.5, 8).isOverMaxPitch, false);
equal(mix.tempo(120, 127).isOverMaxPitch, false);
equal(mix.tempo(120, 112.6).isOverMaxPitch, true);
equal(mix.tempo(100, 106).isOverMaxPitch, false);
equal(mix.tempo(100, 106.0000000005).isOverMaxPitch, false); // Swift's 1e-9 tolerance.
equal(mix.tempo(100, 106.000000002).isOverMaxPitch, true);
// All zero scores: smaller pitch wins, rather than blindly keeping single time.
equal(mix.tempo(100, 150).multiplier, 0.5);
equal(mix.tempo(100, 10).multiplier, 2);
equal(mix.tempo(100, 200 / 3).multiplier, 1); // Equal pitch tie keeps x1.

// MixCheckTests.keyTable. Rotate each case through all 12 numbers, both rings.
for (const [to, relation, score] of [
  ["8A", "same", 1], ["9A", "up1", 0.9], ["7A", "down1", 0.9], ["8B", "relative", 0.9],
  ["10A", "boost2", 0.7], ["9B", "diagonal", 0.7], ["3A", "lift7", 0.6],
  ["6A", "drop2", 0.5], ["1A", "drop7", 0.5], ["11A", "clash", 0.2]
]) {
  equal(mix.keyRelation("8A", to), relation);
  equal(mix.baseKeyScore(relation), score);
  for (let rotation = 0; rotation < 12; rotation++) {
    const turn = code => `${(Number(code.slice(0, -1)) - 1 + rotation) % 12 + 1}${code.at(-1)}`;
    equal(mix.keyRelation(turn("8A"), turn(to)), relation, `rotated ${to}`);
  }
}
equal(mix.baseKeyScore("unknown"), null);
equal(mix.keyFactor(null, "8A"), null);
equal(mix.keyRelation("12A", "1A"), "up1");
equal(mix.keyRelation("1A", "12A"), "down1");
equal(mix.keyRelation("8B", "7A"), "diagonal");
equal(mix.keyRelation("8A", "7B"), "clash");
equal(mix.keyRelation("8B", "9A"), "clash");

// MixCheckTests.pitchShiftOptions and tricks; scores are the MixCheck table's,
// not the older Camelot.keyRelation scores (0.92, 0.88, etc.).
for (const [to, relation, shift, score] of [
  ["3A", "lift7", -1, 0.9], ["11A", "clash", -2, 0.7],
  ["9A", "up1", 0, 0.9], ["2B", "clash", 1, 0.6]
]) {
  const key = mix.keyFactor("8A", to);
  equal(key.relation, relation); equal(key.shift, shift); near(key.score, score, `key ${to}`);
}
// CamelotTests.transpose and every key's round trip, with JS/Swift rounding.
equal(mix.transpose("8A", 1), "3A");
equal(mix.transpose("8A", -1.5), "1A");
equal(mix.transpose("8A", NaN), "8A");
equal(mix.KEYS.length, 24);
equal(mix.parseKey("8A").name, "A minor");
equal(mix.parseKey("8B").name, "C major");
equal(mix.parseKey("2B").name, "F♯ major");
equal(mix.parseKey("13A"), null);
for (const key of mix.KEYS) {
  for (const shift of [-12, -2, -1, 0, 1, 2, 12]) {
    equal(mix.transpose(mix.transpose(key.code, shift), -shift), key.code);
  }
}

// MixCheckTests.missingFactors: this page intentionally has only key and tempo.
near(mix.check("8A", "9A", 128, 128).score, 0.9, "missing factors renormalize");
equal(mix.check("8A", "9A", 126, 128).band, "shouldWork");
near(mix.check("8A", "8A", null, null).score, 1, "key only");
near(mix.check(null, null, 120, 123).score, 0.9, "tempo only");
equal(mix.check(null, null, null, null).band, "unknown");
equal(mix.check(null, null, null, null).score, null);
// MixCheckTests.maxPitchCapsTheBand: custom maximum changes the band, not score.
const free = mix.check("8A", "8A", 120, 123);
const strict = mix.check("8A", "8A", 120, 123, 2);
equal(free.band, "shouldWork"); equal(strict.band, "needsTrick");
equal(strict.trick, "pitch"); equal(strict.score, free.score);
// MixCheckTests.playedKey's suggested shift (played-key overrides need a library).
equal(mix.check("8A", "3A", 128, 128).band, "needsTrick");
equal(mix.check("8A", "3A", 128, 128).trick, "keyShift");
equal(mix.check("8A", "2B", 128, 128).trick, "keyShift");
equal(mix.check("8A", "8A", 128, 132.5).trick, "pitch");

// MixCheckTests.pitchRide and tempoGates. Actual source cutoff is 13.5%.
for (const bpm of [107, 110, 112, 113, 113.5]) {
  const result = mix.check("8A", "8A", 100, bpm);
  equal(result.band, "needsTrick", `ride at ${bpm}`);
  equal(result.trick, "pitch"); equal(result.lead, "tempo");
}
equal(mix.check("8A", "8A", 100, 113.50001).band, "unlikely");
near(mix.check("8A", "8A", 100, 114).score, 0.1, "14% gate");
equal(mix.check("8A", "8A", 100, 114).band, "unlikely");
equal(mix.check("8A", "8A", 100, 117).score, 0);
const ritual = mix.check("2B", "2A", 115, 130);
equal(ritual.band, "needsTrick"); equal(ritual.trick, "pitch");
assert.ok(ritual.tempo.pitch > 13 && ritual.score < 0.3); checks++;
// Pitch has priority when both tempo and a key shift need a trick.
equal(mix.check("8A", "3A", 100, 112).trick, "pitch");
equal(mix.check("8A", "8A", 128, 64).band, "shouldWork");
equal(mix.check("8A", "8A", 64, 128).band, "shouldWork");
for (const [score, band] of [[1, "shouldWork"], [0.75, "shouldWork"], [0.749999, "needsTrick"], [0.5, "needsTrick"], [0.499999, "hard"], [0.3, "hard"], [0.299999, "unlikely"]]) equal(mix.bandForScore(score), band);

// MixCheckText's percent precision/sign and the actual English band strings.
equal(mix.percentText(1.5873), "+1.6%"); equal(mix.percentText(-12), "−12%");
equal(mix.percentText(0), "±0.0%"); equal(mix.percentText(-0.04), "±0.0%");
equal(mix.percentText(1.25), "+1.2%"); equal(mix.percentText(1.05), "+1.0%");
equal(mix.percentText(12.5), "+12%"); equal(mix.percentText(13.5), "+14%");
equal(mix.bandText(strict), "Needs a trick: ride the pitch");
equal(mix.shiftText(-1), "works if you pitch song B down a semitone");
equal(mix.shiftText(2), "works if you pitch song B up two semitones");

// Every pair: a named trick and lead are required for Needs a trick.
for (const a of mix.KEYS) for (const b of mix.KEYS) for (const bpm of [64, 126, 128, 132.5, 140, 146]) {
  const result = mix.check(a.code, b.code, 128, bpm);
  assert.ok(Number.isFinite(result.score) && result.score >= 0 && result.score <= 1); checks++;
  if (result.band === "needsTrick") { assert.ok(result.trick && result.lead); checks++; }
  else equal(result.trick, null);
}

// The browser build must load without CommonJS, modules or network access.
const source = readFileSync(new URL("mix-check.js", import.meta.url), "utf8");
const browser = vm.createContext({});
vm.runInContext(source, browser);
equal(browser.StarhopMix.check("8A", "9A", 126, 128).band, "shouldWork");
console.log(`Passed ${checks} checks: Swift key/tempo cases, bands, boundaries, wheel wrap and browser loading.`);
