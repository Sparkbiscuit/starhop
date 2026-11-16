// Emits the Swift literal lines for NICK_NOTES and the SHA-256 of the notes joined by U+0000.
import { createHash } from 'node:crypto';
import { NICK_NOTES } from '../../web/src/lib/fixtures/nick-notes.ts';
for (const note of NICK_NOTES) {
  if (/[\u0000-\u0009\u000b-\u001f"\\]/.test(note)) throw new Error('needs more escaping');
  console.log('        ' + JSON.stringify(note) + ',');
}
console.log('count', NICK_NOTES.length);
console.log('sha256', createHash('sha256').update(NICK_NOTES.join('\u0000'), 'utf8').digest('hex'));
console.log('utf16', NICK_NOTES.map((n) => n.length).join(','), 'codepoints', NICK_NOTES.map((n) => [...n].length).join(','));
