// Tunable constants, gathered in one place so the evaluation harness can sweep them.
// Values were chosen on the tuning split of tools/analyzer-eval (see RESULTS.md).

export const P = {
  // --- resampling ---
  targetRate: 11025,

  // --- onset envelope ---
  onsetWin: 256,
  onsetHop: 64,
  onsetBands: 24,
  onsetGamma: 200,
  onsetLag: 2,
  onsetLowHz: 160,
  /** Seconds subtracted from frame-centre time to get the onset time (calibrated on synthetic clicks). */
  onsetDelay: 0,

  // --- tempo ---
  tempoStep: 0.1,
  combSeconds: 8,
  combBinaryWeight: 0.5,
  twoBeatWeight: 0.9,
  priorCenter: 120,
  priorSigma: 2.0,
  phaseLowWeight: 1.0,
  snapTolerance: 0.15,
  /** Above bpmMax a doubled tempo is reported only up to this BPM... */
  fastMaxBpm: 190,
  /** ...and only when off-beat strength / on-beat strength reaches this in the full or the low band. */
  fastOffbeatRatio: 1.25,
  inRangeOffbeatRatio: 0.95,
  fastCombRatio: 0.75,

  // --- key ---
  keyWin: 4096,
  keyHop: 1024,
  keyMinHz: 50,
  keyMaxHz: 3000,
  keyPeakRel: 0.01,
  keyMagPower: 1.0,
  keyHarmonics: 4,
  keyHarmonicDecay: 0.6,
  keyProfile: 'krumhansl' as string,
  keyPcpThreshold: 0,
  keyFrameNorm: 0,
  keyHiRolloffHz: 750,
  keyMedianFrames: 2,
  keyBackgroundBins: 0,
  keyBackgroundScale: 1,
  keyOvertoneAtten: 1,
  keyOvertoneRel: 0.5,
  keyBassMaxHz: 200,
  keyBassWeight: 0,
  keyChromaPower: 1,
  keyUseTuning: true,
  keySegmentFrames: 0,
  keySegmentWeight: 0,
};
