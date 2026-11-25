#!/usr/bin/env bash
# The verification record: what Tools/verify.sh writes when a commit passes, and what
# Tools/release/upload-testflight.sh reads before it archives. Sourced by both; not run on its own.
# Needs ROOT (the checkout) to be set. Tests: Tools/release/tests/test_verify_gate.py.
#
# The records live in the git common dir (starhop-verify/<full sha>.ok), not in the checkout. Every
# worktree of the repo shares one common dir, so a pass in any worktree is seen by the clean worktree
# the uploads run from (build/release-wt), and none of it is ever committed or cleaned away with a worktree.
#
# A record is plain text:
#   starhop-verify 1
#   commit=<full sha>
#   mode=default|full
#   date=<UTC>
#   xcode=<version line>
#   stage <name> pass <seconds>s [note]       one line per stage, in order
# --quick runs never write one, so a record always means the whole gate ran on a clean tree.

gate_dir() {
  local common
  common="$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir)" || return 1
  printf '%s/starhop-verify\n' "$common"
}

gate_record_path() { printf '%s/%s.ok\n' "$(gate_dir)" "$1"; }   # gate_record_path <full sha>

# gate_write_record <full sha> <mode> <xcode version> <stages file>   (atomic: a half record never exists)
gate_write_record() {
  local sha="$1" mode="$2" xcode="$3" stages="$4" dir path tmp
  dir="$(gate_dir)" || return 1
  mkdir -p "$dir"
  path="$dir/$sha.ok"
  tmp="$(mktemp "$dir/.tmp.XXXXXX")" || return 1
  { printf 'starhop-verify 1\ncommit=%s\nmode=%s\ndate=%s\nxcode=%s\n' "$sha" "$mode" "$(date -u +%FT%TZ)" "$xcode"
    cat "$stages"; } > "$tmp"
  mv "$tmp" "$path"
}

# gate_check <full sha> <clean: 1 or 0>
# Sets GATE_STATUS (ok, dirty, missing, stale or bad) and GATE_MESSAGE; returns 0 only for ok.
# stale: records exist, but for other commits only. bad: the commit's record is unreadable, isn't a
# default or --full run, or has a stage that didn't pass.
gate_check() {
  local sha="$1" clean="$2" dir path newest mode stage_lines bad_lines
  GATE_STATUS=""; GATE_MESSAGE=""
  if [[ "$clean" != 1 ]]; then
    GATE_STATUS=dirty
    GATE_MESSAGE="the tree has uncommitted changes, and a record covers only a clean commit"
    return 1
  fi
  dir="$(gate_dir)" || { GATE_STATUS=bad; GATE_MESSAGE="can't find the git common dir"; return 1; }
  path="$dir/$sha.ok"
  if [[ ! -f "$path" ]]; then
    newest="$(ls -t "$dir"/*.ok 2>/dev/null | head -1 || true)"
    if [[ -n "$newest" ]]; then
      GATE_STATUS=stale
      GATE_MESSAGE="no record for ${sha:0:10}; the newest is for $(basename "$newest" .ok | cut -c1-10) ($(sed -n 's/^mode=//p;s/^date=//p' "$newest" | tr '\n' ' ' | sed 's/ $//'))"
    else
      GATE_STATUS=missing
      GATE_MESSAGE="no record for ${sha:0:10}; Tools/verify.sh hasn't passed on it"
    fi
    return 1
  fi
  mode="$(sed -n 's/^mode=//p' "$path" | head -1)"
  stage_lines="$(grep -c '^stage ' "$path" || true)"
  bad_lines="$(grep '^stage ' "$path" | grep -vc '^stage [^ ]* pass ' || true)"
  if [[ "$(head -1 "$path")" != "starhop-verify 1" || "$(sed -n 's/^commit=//p' "$path" | head -1)" != "$sha" \
        || ( "$mode" != default && "$mode" != full ) || "$stage_lines" -lt 1 || "$bad_lines" -ne 0 ]]; then
    GATE_STATUS=bad
    GATE_MESSAGE="the record for ${sha:0:10} is unreadable, isn't a default or --full run, or has a stage that didn't pass ($path)"
    return 1
  fi
  GATE_STATUS=ok
  GATE_MESSAGE="verified: $mode run of ${sha:0:10} passed $(sed -n 's/^date=//p' "$path" | head -1) ($stage_lines stages)"
  return 0
}

# gate_log_skip <full sha> <reason>: appends "date commit reason" to starhop-verify/skips.log.
gate_log_skip() {
  local dir reason
  dir="$(gate_dir)" || return 1
  mkdir -p "$dir"
  reason="$(printf '%s' "$2" | tr '\n\r' '  ')"
  printf '%s %s %s\n' "$(date -u +%FT%TZ)" "$1" "$reason" >> "$dir/skips.log"
}
