#!/bin/zsh
# Applies one mutation at a time to the port, runs the parity suites, and restores the file.
# Each mutation should make at least one test fail.
set -u
root=/Users/nichris/Desktop/Starhop/.claude/worktrees/wf_229ae669-097-4
src=$root/Packages/StarhopCore/Sources/StarhopCore
backup=$root/build/parity/backup
mkdir -p $backup

mutate() {
  local file=$1 from=$2 to=$3 label=$4
  cp "$src/$file" "$backup/mutant.swift"
  FROM="$from" TO="$to" /usr/bin/perl -0pi -e 'BEGIN { $f = $ENV{FROM}; $t = $ENV{TO} } s/\Q$f\E/$t/' "$src/$file"
  if cmp -s "$src/$file" "$backup/mutant.swift"; then
    echo "MUTATION NOT APPLIED: $label"
    return
  fi
  local out
  out=$(/usr/bin/perl -e 'alarm 900; exec @ARGV' swift test --package-path $root/Packages/StarhopCore 2>&1)
  cp "$backup/mutant.swift" "$src/$file"
  local summary
  summary=$(echo "$out" | grep -aE "Test run with" | tail -1)
  echo "$label => $summary"
}

mutate NotesParser/NotesParser.swift 'JSText.utf16Length($0) < 4' '$0.count < 4' 'UTF-16 length -> scalar count'
mutate Graph/TransitionGraph.swift '? 0.05 : 0)' '? 0.0500001 : 0)' 'idea penalty off by 1e-7'
mutate Camelot/JSMath.swift 'let rounded = x - floor >= 0.5 ? floor + 1 : floor' 'let rounded = x.rounded()' 'Math.round -> rounded()'
mutate NotesParser/TextNormalizer.swift 'case "'"'"'", "\u{2018}", "\u{2019}":' 'case "\u{2018}", "\u{2019}":' 'apostrophe no longer dropped'
mutate NotesParser/JSText.swift ', 0x3000, 0xFEFF:' ', 0x3000:' 'U+FEFF not whitespace'
mutate Camelot/JSMath.swift 'if a.isNaN || b.isNaN { return .nan }' '' 'Math.max without NaN'
mutate NotesParser/NotePatterns.swift 'for spaceBeforeDash in [true, false]' 'for spaceBeforeDash in [false, true]' 'dash alternatives swapped'
mutate Graph/TransitionGraph+Paths.swift '.sorted { ($0.element.cost, $0.offset) < ($1.element.cost, $1.offset) }' '.sorted { ($0.element.cost, -$0.offset) < ($1.element.cost, -$1.offset) }' 'Yen candidates unstable'
