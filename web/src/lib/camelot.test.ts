import { describe, it, expect } from 'vitest';
import { toCamelot, fromCamelot, camelotString, openKeyString, parseKey, keyRelation, tempoRelation, transpose, compatibleKeys, formatKey } from './camelot.ts';
import type { MusicalKey } from './audio/types.ts';

const K = (s: string) => parseKey(s)!;
describe('camelot', () => {
  it('maps the wheel', () => {
    expect(camelotString(toCamelot(K('Am')))).toBe('8A');
    expect(camelotString(toCamelot(K('C')))).toBe('8B');
    expect(camelotString(toCamelot(K('F#m')))).toBe('11A');
    expect(camelotString(toCamelot(K('Gb')))).toBe('2B');
    expect(camelotString(toCamelot(K('G flat')))).toBe('2B');
    expect(camelotString(toCamelot(K('Ebm')))).toBe('2A');
    expect(camelotString(toCamelot(K('B')))).toBe('1B');
    expect(openKeyString(toCamelot(K('C')))).toBe('1d');
    expect(openKeyString(toCamelot(K('Am')))).toBe('1m');
    expect(formatKey(K('8A'), 'musical')).toBe('Am');
    expect(formatKey(K('1m'), 'camelot')).toBe('8A');
    expect(formatKey(K('6d'), 'camelot')).toBe('1B');
  });
  it('round-trips every key', () => {
    for (let t = 0; t < 12; t++) for (const mode of ['major', 'minor'] as const) {
      const k = { tonic: t, mode } as MusicalKey;
      expect(fromCamelot(toCamelot(k))).toEqual(k);
    }
  });
  it('names relations', () => {
    expect(keyRelation(K('8A'), K('8A')).kind).toBe('same');
    expect(keyRelation(K('8A'), K('9A')).kind).toBe('up1');
    expect(keyRelation(K('12A'), K('1A')).kind).toBe('up1');
    expect(keyRelation(K('1A'), K('12A')).kind).toBe('down1');
    expect(keyRelation(K('8A'), K('8B')).kind).toBe('relative');
    expect(keyRelation(K('8A'), K('10A')).kind).toBe('boost2');
    expect(keyRelation(K('8A'), K('3A')).kind).toBe('lift7');
    expect(keyRelation(K('8A'), K('9B')).kind).toBe('diagonal');
    expect(keyRelation(K('8B'), K('7A')).kind).toBe('diagonal');
    expect(keyRelation(K('8A'), K('2B')).kind).toBe('clash');
  });
  it('lists compatible keys', () => {
    expect(compatibleKeys(K('8A')).map(x => camelotString(toCamelot(x.key)))).toEqual(['8A', '9A', '7A', '8B', '10A', '9B', '3A']);
  });
  it('compares tempos with double and half time', () => {
    expect(tempoRelation(124, 126)!.pct).toBeCloseTo(1.61, 1);
    expect(tempoRelation(128, 64)!.multiplier).toBe(2);
    expect(tempoRelation(87, 174)!.multiplier).toBe(0.5);
  });
  it('transposes', () => { expect(formatKey(transpose(K('Am'), 1), 'musical')).toBe('B♭m'); });
});
