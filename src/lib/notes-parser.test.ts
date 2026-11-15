import { describe, it, expect } from 'vitest';
import { parseNotes } from './notes-parser.ts';
import { NICK_NOTES } from './fixtures/nick-notes.ts';

const q = (p: ReturnType<typeof parseNotes>, id: string) => p.refs.find(r => r.id === id)?.query;
const pairs = (p: ReturnType<typeof parseNotes>) => p.links.map(l => `${q(p, l.from)} ${l.kind === 'mashup' ? 'x' : '>'} ${q(p, l.to)}${l.rating ? ' *' + l.rating : ''}${l.tentative ? ' ?' : ''}${l.notes.length ? ' [' + l.notes.join('; ') + ']' : ''}`);

describe('parseNotes on real DJ notes', () => {
  const p = parseNotes(NICK_NOTES);
  it('finds the chains, mashups, ratings and notes', () => {
    expect(pairs(p)).toEqual([
      'Brand new Chanel slayyyter > Wasted tiesto *3 [In G♭]',
      'Wasted tiesto > ritual tiesto',
      'ritual tiesto > saving up *5',
      'Say my name x get lucky',
      'San frandisco > 3am',
      '3am > messy',
      'Tank > batman theme [Mix]',
      'Danza lucky chops x Danza kuduuro',
      'Danza kuduuro > open hearts',
      'messy > judas',
      'What the hell x language [die right now?]',
      'Radw > joost ?',
      'Kein kokain > pretty fly for a white guy',
      'In your eyes > January',
      'Wayside ninajirachi > dummo loop wavedash',
    ]);
    // the 🔥 count is kept even when capped
    expect(p.links.find(l => l.rating === 5)!.fires).toBe(9);
  });
  it('fixes the first transition rating from the fires', () => {
    expect(p.links[0].rating).toBe(3);
  });
  it('merges repeats and short forms', () => {
    const qs = p.refs.map(r => r.query);
    expect(qs.filter(x => /^ritual/i.test(x))).toEqual(['ritual tiesto']);
    expect(qs.filter(x => /^spring/i.test(x))).toEqual(['Spring ski aggu']);
    expect(qs.filter(x => /^messy/i.test(x))).toEqual(['messy']);
  });
  it('skips the note title and keeps hints', () => {
    expect(p.skipped.map(s => s.text)).toEqual(['Dj and such']);
    const out = p.refs.find(r => r.query === 'Outside tourist')!;
    expect(out.titleHint).toBe('Outside');
    expect(out.artistHint).toBe('tourist');
  });
  it('keeps standalone songs', () => {
    const qs = p.refs.map(r => r.query);
    for (const s of ['I follow rivers', 'Make you mine Madison beer', 'Friends now former hero', 'Ikkimel', 'wanderhure', 'fkk', 'Gimme love laszewo']) expect(qs).toContain(s);
  });
});

describe('parseNotes edge cases', () => {
  it('handles arrows and vs', () => {
    const p = parseNotes(['A -> B → C', 'D vs. E']);
    expect(pairs(p)).toEqual(['A > B', 'B > C', 'D x E']);
  });
  it('keeps names with a slash', () => {
    const p = parseNotes(['Back in black AC/DC > Thunderstruck']);
    expect(pairs(p)).toEqual(['Back in black AC/DC > Thunderstruck']);
  });
  it('a lone first line is kept when the note has one line', () => {
    const p = parseNotes(['Levels avicii']);
    expect(p.refs.map(r => r.query)).toEqual(['Levels avicii']);
  });
});
