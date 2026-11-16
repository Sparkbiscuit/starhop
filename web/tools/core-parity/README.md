# Core parity tools

Scripts the Core port and its review used on 2026-11-15 to check StarhopCore against the web's TypeScript. They ran from a gitignored `build/parity` and `build/review` folder, so some paths inside still point there; adjust them before running.

- `generate.mjs`, `tables.mjs`, `edges.mjs`, `fixture.mjs`: run camelot.ts, graph.ts and notes-parser.ts under Node and write the expected values the Swift parity tests hold.
- `run-web-tests.mjs` with `vitest-shim.mjs`: runs the web's three test files without node_modules.
- `mutate.sh`: breaks the Swift port one line at a time to prove the tests catch it.
- `fuzz-gen.mjs`, `fuzz-chars.mjs`, `fuzz-num.mjs`, `line.mjs`, `shortforms.mjs`, `speed.mjs`: the review's differential fuzz and speed probes. `ZZReviewFuzzTests.swift.txt` is the Swift side that replays the fuzz cases.
