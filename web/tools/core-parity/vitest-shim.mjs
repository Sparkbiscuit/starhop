// A tiny stand-in for vitest so the web's suites run under plain Node (no npm install).
const results = { pass: 0, fail: 0, expects: 0, cases: [] };
let prefix = [];
const queue = [];
export function describe(name, fn) { prefix.push(name); fn(); prefix.pop(); }
export function it(name, fn) { queue.push({ name: [...prefix, name].join(' > '), fn }); }
const eq = (a, b) => JSON.stringify(a) === JSON.stringify(b);
function make(actual, negate = false) {
  const check = (ok, msg) => { results.expects++; if (negate ? ok : !ok) throw new Error(msg + ' (actual ' + JSON.stringify(actual) + ')'); };
  const api = {
    toBe: (v) => check(Object.is(actual, v), 'toBe ' + JSON.stringify(v)),
    toEqual: (v) => check(eq(actual, v), 'toEqual ' + JSON.stringify(v)),
    toContain: (v) => check(actual.includes(v), 'toContain ' + JSON.stringify(v)),
    toBeCloseTo: (v, d = 2) => check(Math.abs(actual - v) < Math.pow(10, -d) / 2, 'toBeCloseTo ' + v),
  };
  if (!negate) api.not = make(actual, true);
  return api;
}
export const expect = (a) => make(a);
export function run() {
  for (const t of queue) {
    try { t.fn(); results.pass++; results.cases.push(t.name); } catch (e) { results.fail++; console.log('FAIL', t.name, e.message); }
  }
  return results;
}
