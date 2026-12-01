#!/bin/bash
# Compiles compose.swift with the wordmark's drawing (Tools/promo/identity/comet.swift) into the binary named, unless
# that binary is newer than both. Swift runs top-level code only from a file called main.swift, so compose.swift
# goes in as a copy by that name, next to the binary.
#
#   Tools/storeshots/compile.sh <binary>
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
bin="$1"
comet="$root/Tools/promo/identity/comet.swift"
if [[ -x $bin && $bin -nt $here/compose.swift && $bin -nt $comet ]]; then exit 0; fi
src="$(dirname "$bin")/compose.src"
mkdir -p "$src"
cp "$here/compose.swift" "$src/main.swift"
echo "compiling compose.swift" >&2
swiftc -O "$src/main.swift" "$comet" -o "$bin"
