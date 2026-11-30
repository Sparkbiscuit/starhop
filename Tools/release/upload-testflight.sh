#!/usr/bin/env bash
# Archives, validates and uploads Starhop to App Store Connect for INTERNAL TestFlight testing, waits
# for processing, then makes sure the Internal group exists with Nick on it and sets "What to Test".
# With --store the build is a store build instead: App Store Connect can attach it to an App Store version
# (it still goes to the Internal group). Use --store only when Nick has said yes to a store build of this
# version (his yes for 1.0: 2026-11-29). Nothing here submits for App Review; that's his yes, separately.
#
#   Tools/release/upload-testflight.sh                    iPhone and iPad, then the Mac, from this commit
#   Tools/release/upload-testflight.sh ios                iPhone and iPad only (or: macos, all)
#   Tools/release/upload-testflight.sh --validate-only    archive, export and validate; upload nothing
#   Tools/release/upload-testflight.sh --dry-run          print the plan; builds and sends nothing, reads no key
#   Tools/release/upload-testflight.sh --notes "Import your notes and open the map."
#   Tools/release/upload-testflight.sh --store            a store build of both platforms (Nick's yes first)
#
# Options:
#   --dry-run          print what would run and stop: no archive, no key, no network, no files
#   --validate-only    archive, export and validate with Apple; stop before the upload
#   --notes TEXT       What to Test, plain and short
#   --notes-file FILE  the same, from a file (default: Tools/release/whats-to-test.txt)
#   --group NAME       the internal group (default: Internal)
#   --all-users        put every user on the App Store Connect team in the group
#   --no-wait          upload and stop; skips the group and What to Test steps
#   --allow-branch     allow a commit that isn't on origin/main, and HEAD moving during the run (a warning)
#   --allow-dirty      allow uncommitted changes, also ones made during the run (a warning). The build
#                      number is still the commit count
#   --skip-verify "why"  go on without a passing Tools/verify.sh record for this commit: warns, and appends
#                      the reason, commit and date to <git common dir>/starhop-verify/skips.log
#   --store            a store build, not internal testing only (archive.sh --store; check-build.py export
#                      --store). It refuses --skip-verify, --allow-dirty and --allow-branch: a store build is
#                      always a verified, clean commit on origin/main
#
# Nothing is archived unless HEAD has a record from a default or --full Tools/verify.sh run on a clean tree
# (the record is in the git common dir, so any worktree's pass counts). --dry-run says what the check would
# say, and goes on.
#
# Uncommitted changes are edits to tracked files, and untracked files under App/, Widgets/ or Packages/
# that git doesn't ignore: the build compiles those too. Untracked files anywhere else don't count.
#
# In order: refuse uncommitted changes or a commit that isn't on origin/main; look the app record up by
# bundle ID (asc.py check; no record means stop and tell Nick); archive and export (archive.sh); read
# each package back, which must be internal testing only; validate; upload; wait for processing; then
# the group and What to Test.
# The version, build number, commit and folder are decided once, at the start, and passed to archive.sh.
# The folder is build/release/<version>-<build>, or <version>-<build>-dirty when the tree had
# uncommitted changes. HEAD and the uncommitted changes are checked against the start before and after
# each archive, and before each validate and each upload. If either changed, the build may not match
# its commit, so the run stops there and says what was already uploaded. Don't edit or commit in this
# checkout while a release runs. --allow-branch and --allow-dirty make that change a warning instead.
# A stop before any upload says to run it again. A stop after one platform went up gives the command
# for the platforms left, because that platform would refuse the same build number again.
# App Store Connect takes each build number once per version. To upload the same commit again, give it
# a higher number: BUILD_NUMBER=58 Tools/release/upload-testflight.sh
# The upload uses the App Store Connect API key in ~/.appstoreconnect/ (never printed).

source "$(dirname "$0")/common.sh"
source "$RELEASE_TOOLS/verify-gate.sh"

validate_only=0
dry=0
wait=1
notes=""
notes_file="$RELEASE_TOOLS/whats-to-test.txt"
group=Internal
all_users=0
allow_branch=0
allow_dirty=0
skip_verify=0
skip_reason=""
store=0
names=()
options=()   # the options that change an upload, as given, for the command that finishes a stopped run
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) dry=1; shift ;;
    --validate-only) validate_only=1; shift ;;
    --notes) notes="${2:-}"; [[ -n "$notes" ]] || die "--notes needs the text"; options+=("$1" "$2"); shift 2 ;;
    --notes-file) notes_file="${2:-}"; [[ -n "$notes_file" ]] || die "--notes-file needs a file"; options+=("$1" "$2"); shift 2 ;;
    --group) group="${2:-}"; [[ -n "$group" ]] || die "--group needs a name"; options+=("$1" "$2"); shift 2 ;;
    --all-users) all_users=1; options+=("$1"); shift ;;
    --no-wait) wait=0; options+=("$1"); shift ;;
    --allow-branch) allow_branch=1; options+=("$1"); shift ;;
    --allow-dirty) allow_dirty=1; options+=("$1"); shift ;;
    --store) store=1; options+=("$1"); shift ;;
    --skip-verify) skip_reason="${2:-}"; [[ -n "$skip_reason" ]] || die '--skip-verify needs the reason, in quotes'; skip_verify=1; options+=("$1" "$2"); shift 2 ;;
    -h|--help) sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) die "unknown option $1" ;;
    *) names+=("$1"); shift ;;
  esac
done
expand_platforms ${names[@]+"${names[@]}"}
if [[ $store -eq 1 ]]; then
  [[ $skip_verify -eq 0 ]] || die "--store refuses --skip-verify: a store build needs a passing Tools/verify.sh record"
  [[ $allow_dirty -eq 0 && $allow_branch -eq 0 ]] \
    || die "--store refuses --allow-dirty and --allow-branch: a store build is a clean commit on origin/main"
fi
if [[ -z "$notes" ]]; then
  [[ -f "$notes_file" ]] || die "no What to Test text: $notes_file doesn't exist"
  notes="$(cat "$notes_file")"
fi

# Decided once, here, and exported with this script's PID: archive.sh joins this run, and every step
# below uses these same values. check_run stops the run if HEAD moves or a file changes (common.sh).
run_args=()
[[ $allow_dirty -eq 0 ]] || run_args+=(--allow-dirty)
[[ $allow_branch -eq 0 ]] || run_args+=(--allow-branch)
start_run ${run_args[@]+"${run_args[@]}"}

# Only commits that are on main get uploaded, so a TestFlight build is always something that landed.
if [[ $validate_only -eq 0 && $dry -eq 0 ]]; then
  if ! run_was_clean && [[ $allow_dirty -eq 0 ]]; then
    changes="$(path_names "$STARHOP_RUN_CHANGES")"
    die "there are uncommitted changes${changes:+ ($changes)}; commit them, or pass --allow-dirty"
  fi
  if [[ $allow_branch -eq 0 ]]; then
    git -C "$ROOT" fetch --quiet origin main \
      || die "could not fetch origin/main to check this commit is on it (or pass --allow-branch)"
    git -C "$ROOT" merge-base --is-ancestor "$STARHOP_RUN_COMMIT" origin/main \
      || die "HEAD $commit is not on origin/main; land it first (or pass --allow-branch)"
  fi
fi

# The verification gate: Tools/verify.sh must have passed on this exact commit (clean tree, default or --full).
if gate_check "$STARHOP_RUN_COMMIT" "$STARHOP_RUN_CLEAN"; then
  note "verify gate: $GATE_MESSAGE"
  [[ $skip_verify -eq 0 ]] || note "verify gate: --skip-verify isn't needed here, so nothing is logged"
else
  refusal="$GATE_MESSAGE. Run Tools/verify.sh on this commit (or pass --skip-verify \"reason\", which is logged)"
  if [[ $skip_verify -eq 1 ]]; then
    if [[ $dry -eq 1 ]]; then
      note "verify gate: WOULD GO ON with --skip-verify: $GATE_MESSAGE; it would log \"$skip_reason\""
    else
      printf 'WARNING: skipping the verification gate (%s). Reason: %s\n' "$GATE_MESSAGE" "$skip_reason" >&2
      gate_log_skip "$STARHOP_RUN_COMMIT" "$skip_reason" || die "couldn't write the skip log"
      note "verify gate: skipped, logged in $(gate_dir)/skips.log"
    fi
  elif [[ $dry -eq 1 ]]; then
    note "verify gate: WOULD REFUSE: $refusal"
  else
    die "$refusal"
  fi
fi

if [[ $dry -eq 0 ]]; then
  load_api_key
  resolve_app_id
fi

kind="internal TestFlight"
[[ $store -eq 0 ]] || kind="a STORE build (TestFlight's Internal group too; App Review is Nick's separate yes)"
say "Starhop $version ($build), commit $commit, $kind: ${PLATFORMS[*]}$([[ $dry -eq 0 ]] || echo ' (DRY RUN)')"

# Archive and export into $dir (reuses an untainted archive of this exact clean commit).
archive_args=()
[[ $dry -eq 0 ]] || archive_args+=(--dry-run)
[[ $store -eq 0 ]] || archive_args+=(--store)
check_mode=()
[[ $store -eq 0 ]] || check_mode=(--store)
"$RELEASE_TOOLS/archive.sh" ${archive_args[@]+"${archive_args[@]}"} "${PLATFORMS[@]}"

if [[ $dry -eq 1 ]]; then
  for p in "${PLATFORMS[@]}"; do
    package="$dir/$p/app-store/$APP_NAME.$(package_ext "$p")"
    if [[ $store -eq 0 ]]; then note "$p: would read the package back (check-build.py export: it must be internal testing only), then:"
    else note "$p: would read the package back (check-build.py export --store: it must be a store build), then:"; fi
    note "$p:   xcrun altool --validate-app -f ${package#"$ROOT"/} -t $(altool_platform "$p") <api key args>"
    [[ $validate_only -eq 1 ]] && continue
    note "$p:   xcrun altool --upload-app -f ${package#"$ROOT"/} -t $(altool_platform "$p") <api key args>"
    [[ $wait -eq 0 ]] && continue
    note "$p:   asc wait-build --version $version --build $build --platform $p"
    note "$p:   asc testflight --version $version --build $build --platform $p --group $group$([[ $all_users -eq 0 ]] || echo ' --all-users') --notes <${#notes} characters>"
  done
  say "Dry run done: nothing was built, validated or uploaded."
  exit 0
fi

later=()
uploaded=""
upload_outcome() {  # upload_outcome <platform>: what was and wasn't uploaded, for check_run
  if [[ -z "$uploaded" ]]; then echo "Nothing was uploaded."
  else echo "Nothing was uploaded for $1. Already uploaded: $uploaded."; fi
}

# shell_word <word>: the word as it would be typed in a shell, quoted only when it has to be.
shell_word() {
  local plain='^[A-Za-z0-9_./:=@%+,-]+$'
  if [[ "$1" =~ $plain ]]; then printf '%s' "$1"
  else printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; fi
}

# resume_command: the command that uploads the platforms not uploaded yet, with this run's options and
# its BUILD_NUMBER override, if any. Empty when every platform is uploaded. check_run gives it after a
# stop (RUN_RESUME in common.sh).
resume_command() {
  local p words=() left=""
  for p in "${PLATFORMS[@]}"; do
    case ", $uploaded, " in *", $p, "*) ;; *) left="$left $p" ;; esac
  done
  [[ -n "$left" ]] || return 0
  [[ -z "${BUILD_NUMBER:-}" ]] || words+=("BUILD_NUMBER=$BUILD_NUMBER")
  words+=(Tools/release/upload-testflight.sh)
  for p in ${options[@]+"${options[@]}"}; do words+=("$(shell_word "$p")"); done
  printf '%s%s\n' "${words[*]}" "$left"
}

# resume_after_failure: after a failed validate or upload, once another platform is up, the command for
# the platforms left (running the whole release again would resend a used build number). Else nothing.
resume_after_failure() {
  [[ -n "$RUN_RESUME" ]] || return 0
  printf '. Already uploaded: %s. Once it is fixed, run: %s' "$uploaded" "$RUN_RESUME"
}

for p in "${PLATFORMS[@]}"; do
  check_run "$p" "before validating" "$(upload_outcome "$p")"
  ext="$(package_ext "$p")"
  package="$(first_package "$dir/$p/app-store")" || die "$p: no .$ext in $dir/$p/app-store"
  [[ "$package" == *."$ext" ]] || die "$p: expected a .$ext in $dir/$p/app-store, found $(basename "$package")"

  # Internal TestFlight only: never send a package that Apple would let reach external testers or the store.
  # With --store, the other way round: never send one that App Store Connect couldn't attach to a version.
  python3 -I "$RELEASE_TOOLS/check-build.py" export "$package" --bundle-id "$BUNDLE_ID" --build "$build" ${check_mode[@]+"${check_mode[@]}"} \
    || die "$p: $package isn't $([[ $store -eq 0 ]] && echo 'an internal-testing-only' || echo 'a store') export of this build; not validating or uploading it"

  validate_log="$dir/logs/validate-$p.log"
  say "$p: validating with Apple"
  printf 'Starhop %s (%s), commit %s: validate %s\n' "$version" "$build" "$commit" "$p" > "$validate_log"
  if ! xcrun altool --validate-app -f "$package" -t "$(altool_platform "$p")" "${ALTOOL_AUTH[@]}" \
         >>"$validate_log" 2>&1; then
    { grep -a -E 'ERROR|error|description :' "$validate_log" | grep -v 'NSUnderlyingError' | cut -c1-400 | sed 's/^/    /' | head -n 20; } || true
    die "$p: validation failed; the full log is $validate_log$(resume_after_failure)"
  fi
  note "$p: validation passed"
  [[ $validate_only -eq 0 ]] || continue

  check_run "$p" "before uploading" "$(upload_outcome "$p")"
  upload_log="$dir/logs/upload-$p.log"
  say "$p: uploading $(basename "$package") ($(du -h "$package" | cut -f1 | tr -d ' '))"
  printf 'Starhop %s (%s), commit %s: upload %s\n' "$version" "$build" "$commit" "$p" > "$upload_log"
  if ! xcrun altool --upload-app -f "$package" -t "$(altool_platform "$p")" "${ALTOOL_AUTH[@]}" \
         >>"$upload_log" 2>&1; then
    tail -n 12 "$upload_log" | sed 's/^/    /'
    die "$p: the upload failed; the full log is $upload_log$(resume_after_failure)"
  fi
  note "$p: uploaded"
  uploaded="${uploaded:+$uploaded, }$p"
  RUN_RESUME="$(resume_command)"
  printf '%s uploaded %s build %s (%s, commit %s%s)\n' "$(date -u +%FT%TZ)" "$version" "$build" "$p" "$commit" \
    "$([[ $store -eq 0 ]] || echo ', store build')" >> "$dir/uploads.txt"

  # From here on the build is uploaded, so a problem is noted and the next platform still goes up.
  # (asc testflight exits 1 while the API refuses to put Nick in the group; he adds himself once.)
  [[ $wait -eq 1 ]] || continue
  say "$p: waiting for App Store Connect to process the build"
  if ! asc wait-build --version "$version" --build "$build" --platform "$p"; then
    later+=("$p: processing")
    continue
  fi
  group_args=(--group "$group")
  [[ $all_users -eq 0 ]] || group_args+=(--all-users)
  asc testflight --version "$version" --build "$build" --platform "$p" "${group_args[@]}" --notes "$notes" \
    || later+=("$p: the group or What to Test")
done

if [[ $validate_only -eq 1 ]]; then
  say "Validated only; nothing was uploaded."
elif [[ ${#later[@]} -gt 0 ]]; then
  summary="$(printf '%s; ' "${later[@]}")"
  die "uploaded, but these steps need a look (see above): ${summary%; }"
else
  say "Done. Open TestFlight on a device signed in with an internal tester's Apple Account to install."
fi
