import { describe, it, expect } from 'vitest';
import { rankCandidates, confidenceOf } from './match.ts';

const c = (title: string, artist: string, id = title + artist) => ({ appleId: id, title, artist });
describe('matching notes to catalog songs', () => {
  it('prefers the original over a remix, even deep in an artist list', () => {
    const list = [c('brand new chanel$ (Ray Volpe Remix) [Mixed]', 'Slayyyter'), ...Array.from({ length: 30 }, (_, i) => c('Song ' + i, 'Slayyyter')), c('brand new chanel$', 'Slayyyter')];
    const r = rankCandidates('Brand new Chanel slayyyter', list);
    expect(r[0].c.title).toBe('brand new chanel$');
  });
  it('flags one-word titles shared by several songs', () => {
    const r = rankCandidates('3am', [c('3am', 'Łaszewo'), c('3am', 'carobae'), c('3 am', 'Matchbox Twenty')]);
    expect(confidenceOf(r)).toBe('check');
  });
  it('is sure about a clear match', () => {
    const r = rankCandidates('Wasted tiesto', [c('Wasted (feat. Matthew Koma)', 'Tiësto'), c('Wasted (feat. Matthew Koma) [R3hab Remix]', 'Tiësto'), c('Wasted', 'Juice WRLD')]);
    expect(r[0].c.title).toBe('Wasted (feat. Matthew Koma)');
    expect(confidenceOf(r)).toBe('exact');
  });
  it('uses the artist hint', () => {
    const r = rankCandidates('Outside tourist', [c('Outside', 'Calvin Harris'), c('Outside', 'Tourist')], { title: 'Outside', artist: 'tourist' });
    expect(r[0].c.artist).toBe('Tourist');
  });
  it('avoids karaoke and covers', () => {
    const r = rankCandidates('language porter robinson', [c('Language (In the Style of Porter Robinson) [Karaoke Version]', 'Ameritz'), c('Language', 'Porter Robinson')]);
    expect(r[0].c.artist).toBe('Porter Robinson');
  });
});
