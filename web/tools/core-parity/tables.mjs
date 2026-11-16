// Prints the code point ranges V8 uses for /\s/ and /\p{Extended_Pictographic}/u.
const ranges = (test) => {
  const out = [];
  let start = -1;
  for (let cp = 0; cp <= 0x110000; cp++) {
    const hit = cp < 0x110000 && !(cp >= 0xd800 && cp <= 0xdfff) && test(String.fromCodePoint(cp));
    if (hit && start < 0) start = cp;
    if (!hit && start >= 0) { out.push([start, cp - 1]); start = -1; }
  }
  return out;
};
const hex = (n) => '0x' + n.toString(16).toUpperCase().padStart(4, '0');
const fmt = (rs) => rs.map(([a, b]) => `${hex(a)}...${hex(b)}`).join(', ');
const ws = ranges((s) => /^\s$/.test(s));
const trimWs = ranges((s) => s.trim() === '');
const ep = ranges((s) => /^\p{Extended_Pictographic}$/u.test(s));
const dot = ranges((s) => !/^.$/.test(s));
console.log('ws', fmt(ws));
console.log('trim', fmt(trimWs));
console.log('dot-excluded', fmt(dot));
console.log('ep count', ep.length, 'unicode', process.versions.unicode, 'icu', process.versions.icu);
console.log(fmt(ep));
