// Runs the web's camelot, graph and notes-parser suites under Node with the vitest shim.
import { registerHooks } from 'node:module';
const shim = new URL('./vitest-shim.mjs', import.meta.url).href;
registerHooks({
  resolve(specifier, context, next) {
    if (specifier === 'vitest') return { url: shim, shortCircuit: true };
    return next(specifier, context);
  },
});
const { run } = await import(shim);
const file = process.argv[2];
await import(new URL('../../web/src/lib/' + file, import.meta.url).href);
const r = run();
console.log(file, 'cases passed', r.pass, 'failed', r.fail, 'expects', r.expects);
