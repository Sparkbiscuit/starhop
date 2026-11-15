// Builds a Segue backup file from Nick's four DJ notes, with the catalog matches chosen by hand.
// node tools/make-seed.mjs > out.json
const T = {
  chanel: ['6793636948', 'Brand new Chanel slayyyter', 'exact'],
  wasted: ['1440823576', 'Wasted tiesto', 'exact'],
  ritual: ['1464080245', 'ritual tiesto', 'exact'],
  saving: ['1709178108', 'saving up', 'exact'],
  saymyname: ['266809802', 'Say my name', 'check', ['1705899443', '897564278', '296334764']],
  getlucky: ['617154366', 'get lucky', 'exact'],
  rivers: ['471141801', 'I follow rivers', 'check', ['421468395', '1790512113']],
  makeyoumine: ['1729494488', 'Make you mine Madison beer', 'exact'],
  sanfran: ['1479872574', 'San frandisco', 'exact'],
  threeam: ['1819048276', '3am', 'check', ['1771105924', '929825618', '580695852']],
  messy: ['1746042186', 'messy', 'exact'],
  judas: ['1440857433', 'judas', 'exact'],
  spring: ['6766620248', 'Spring -ski aggu', 'exact'],
  tank: ['1521453384', 'Tank', 'exact'],
  batman: ['296670964', 'batman theme', 'check', ['41229142']],
  danza: ['1440636498', 'Danza kuduuro', 'exact'],
  openhearts: ['1793654358', 'open hearts', 'exact'],
  whatthehell: ['532458095', 'What the hell', 'exact'],
  language: ['1509360029', 'language', 'exact'],
  wanderhure: ['1883061943', 'wanderhure', 'exact'],
  outside: ['1831872546', 'Outside -tourist', 'exact'],
  gimmelove: ['1891688091', 'Gimme love laszewo', 'exact'],
  gross: ['1827355736', 'He’s so gross samxemma', 'exact'],
  cops: ['1814574286', 'Cops and robbers sammy virji', 'exact'],
  kokain: ['6788531972', 'Kein kokain', 'exact'],
  prettyfly: ['1440881518', 'pretty fly for a white guy', 'exact'],
  inyoureyes: ['1499386363', 'In your eyes', 'exact'],
  wayside: ['1712055078', 'Wayside ninajirachi', 'exact'],
  dummo: ['1534651014', 'dummo loop wavedash', 'exact'],
  friends: ['1861618683', 'Friends now former hero', 'exact'],
};
const PLACEHOLDERS = {
  january: { title: 'January', artist: 'Find on Apple Music', raw: 'January' },
  luckychops: { title: 'Danza Kuduro', artist: 'Lucky Chops', raw: 'Danza lucky chops' },
};
const LINKS = [
  ['chanel', 'wasted', { rating: 3, notes: 'In G♭', status: 'tested' }],
  ['wasted', 'ritual', {}],
  ['ritual', 'saving', { rating: 5, status: 'tested' }],
  ['saymyname', 'getlucky', { kind: 'mashup' }],
  ['sanfran', 'threeam', {}],
  ['threeam', 'messy', {}],
  ['messy', 'judas', {}],
  ['tank', 'batman', { notes: 'Mix' }],
  ['luckychops', 'danza', { kind: 'mashup' }],
  ['danza', 'openhearts', {}],
  ['whatthehell', 'language', { kind: 'mashup', notes: 'die right now?' }],
  ['kokain', 'prettyfly', {}],
  ['inyoureyes', 'january', {}],
  ['wayside', 'dummo', {}],
];
const IDEAS = [
  ['Ikkimel', 'artist'], ['Ski Aggu', 'artist'], ['Maurice Conrad', 'artist'],
  ['Isaac German playlist', 'note'], ['VICKY', 'unresolved'], ['fkk', 'unresolved'], ['Radw → Joost?', 'note'],
];

const ids = [...new Set(Object.values(T).flatMap(([id, , , alts]) => [id, ...(alts ?? [])]))];
const res = await (await fetch('https://itunes.apple.com/lookup?id=' + ids.join(',') + '&country=us&entity=song')).json();
const byId = new Map(res.results.filter(r => r.wrapperType === 'track').map(r => [String(r.trackId), r]));
const cand = t => ({
  appleId: String(t.trackId), title: t.trackName, artist: t.artistName, album: t.collectionName,
  artwork: t.artworkUrl100?.replace(/\/\d+x\d+(bb)?\.(jpg|png|webp)$/, '/{w}x{h}bb.jpg'),
  durationMs: t.trackTimeMillis, previewUrl: t.previewUrl, url: t.trackViewUrl?.replace(/[?&]uo=\d+/, ''),
  genre: t.primaryGenreName, releaseDate: t.releaseDate, explicit: t.trackExplicitness === 'explicit',
});
const base = Date.parse('2026-11-15T20:22:00Z');
let n = 0;
const tracks = [];
const key = {};
for (const [k, [id, raw, conf, alts]] of Object.entries(T)) {
  const t = byId.get(id);
  if (!t) { console.error('missing', k, id); process.exit(1); }
  const c = cand(t);
  const at = base + n++ * 1000;
  key[k] = 'am:' + id;
  tracks.push({ id: 'am:' + id, ...c, tags: [], addedAt: at, updatedAt: at,
    origin: { kind: 'notes', raw, confidence: conf, alternatives: conf === 'check' ? [c, ...(alts ?? []).map(a => byId.get(a)).filter(Boolean).map(cand)] : undefined } });
}
for (const [k, p] of Object.entries(PLACEHOLDERS)) {
  const at = base + n++ * 1000;
  key[k] = 'local:notes-' + k;
  tracks.push({ id: key[k], title: p.title, artist: p.artist, tags: [], addedAt: at, updatedAt: at, origin: { kind: 'notes', raw: p.raw, confidence: 'check' } });
}
const links = LINKS.map(([a, b, o], i) => ({ id: 'ln:notes' + i, from: key[a], to: key[b], kind: o.kind ?? 'transition', rating: o.rating ?? 0, notes: o.notes, status: o.status ?? 'idea', createdAt: base + i, updatedAt: base + i }));
const ideas = IDEAS.map(([text, kind], i) => ({ id: 'idea:notes' + i, text, kind, source: 'notes', createdAt: base + i }));
console.log(JSON.stringify({ app: 'segue', version: 1, exportedAt: new Date().toISOString(), tracks, links, sets: [], ideas }, null, 1));
