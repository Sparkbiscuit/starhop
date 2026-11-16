import { parseNotes } from '../../web/src/lib/notes-parser.ts';
import { NICK_NOTES } from '../../web/src/lib/fixtures/nick-notes.ts';
const p = parseNotes(NICK_NOTES);
console.log(p.refs.length, p.links.length, p.skipped.length);
