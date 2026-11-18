#!/usr/bin/env bash
# Shared setup for the Tools/release scripts. Sourced by them; not run on its own.
#
# Facts about the app, the version and build number, the App Store Connect API key, the app record
# lookup, and the per-platform names that xcodebuild and altool each use. Every release output goes
# to build/release/<version>-<build>/ (gitignored), with "-dirty" at the end when the tree had
# uncommitted changes as the run started. See start_run.

set -euo pipefail

RELEASE_TOOLS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$RELEASE_TOOLS/../.." && pwd)"

BUNDLE_ID=com.christoforakis.starhop
TEAM_ID=8G2SF9YU87
SCHEME=Starhop
PROJECT="$ROOT/Starhop.xcodeproj"
APP_NAME=Starhop                          # Starhop.app, Starhop.xcarchive, Starhop.ipa, Starhop.pkg
APP_ID=""                                 # the App Store Connect record: resolve_app_id looks it up by bundle ID

RELEASE_ROOT="${STARHOP_RELEASE_DIR:-$ROOT/build/release}"
# Release builds get their own folder, as in Lagoon Air: a local Debug build running at the same time
# can't lock it, and Release objects never mix with Debug ones.
RELEASE_DERIVED="$ROOT/build/DerivedData-release"

say()  { printf '==> %s\n' "$*"; }
note() { printf '    %s\n' "$*"; }
die()  { printf 'error: %s\n' "$*" >&2; exit 1; }

# --- Version and build number ---------------------------------------------------------------
#
# The marketing version lives in project.yml (MARKETING_VERSION). The build number is the plain
# number of commits on HEAD: it goes up with every commit that lands on main, is the same for every
# platform, and the same commit always gets the same number. BUILD_NUMBER=<n> replaces it for one
# run (digits only), for example to upload the same commit again after App Store Connect took 57.
#
# errexit doesn't reach inside $( ), so every caller assigns these to a variable, which does fail.

marketing_version() {
  local version
  [[ -f "$ROOT/project.yml" ]] || die "no project.yml in $ROOT"
  version="$(sed -n 's/^ *MARKETING_VERSION: *"\{0,1\}\([0-9][0-9.]*\)"\{0,1\}.*$/\1/p' "$ROOT/project.yml" | head -1)"
  [[ -n "$version" ]] || die "no MARKETING_VERSION in project.yml"
  printf '%s\n' "$version"
}

build_number() {  # build_number [commit], HEAD by default
  if [[ -n "${BUILD_NUMBER:-}" ]]; then
    [[ "$BUILD_NUMBER" =~ ^[0-9]+$ ]] || die "BUILD_NUMBER is digits only (got '$BUILD_NUMBER')"
    printf '%s\n' "$BUILD_NUMBER"
  else
    git -C "$ROOT" rev-list --count "${1:-HEAD}"
  fi
}

git_commit()     { git -C "$ROOT" rev-parse --short=10 HEAD; }
tree_is_clean()  { local state; state="$(tree_state)" || return 1; [[ -z "$state" ]]; }   # see tree_state

# --- One run, one set of values -----------------------------------------------------------------
#
# A run decides its version, build number, commit and folder once, when it starts, and every step
# uses those. upload-testflight.sh exports them (STARHOP_RUN_*) before it runs archive.sh, and
# archive.sh keeps them. archive.sh run any other way decides its own.
#
# The folder is build/release/<version>-<build>. A tree with uncommitted changes at the start gets its
# own "-dirty" folder, so it never mixes with a clean build of the same commit.
#
# Uncommitted changes means two things here. One is changes to tracked files, staged or not. The other
# is untracked files under App/, Widgets/ or Packages/ that git doesn't ignore. The app target, the
# widget extension and the local packages compile every file in those folders, committed or not, so a
# new file there is part of the build. Untracked files anywhere else don't count, and neither do ignored ones (build outputs, the
# generated Info.plist and project). See untracked_sources.
#
# The run also records HEAD and a fingerprint of the uncommitted changes. Before and after each
# archive, and before each validate and upload, check_run compares them with now. If HEAD moved or a
# file changed, the build may not match its commit, so the run stops. With --allow-branch a moved HEAD
# only warns, and with --allow-dirty a changed file only warns.
#
# start_run [--allow-dirty] [--allow-branch]   decides the values now and exports them
# start_run --join [...]   keeps the values of the run that started this script (with its flags), or
#                          decides its own with the flags given here
# Both set version, build, commit (short) and dir for the script, and RUN_JOINED (1 when it joined).
RUN_JOINED=0
start_run() {
  local join=0 allow_dirty=0 allow_branch=0 head sha='^[0-9a-f]{40}([0-9a-f]{24})?$'
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --join) join=1 ;;
      --allow-dirty) allow_dirty=1 ;;
      --allow-branch) allow_branch=1 ;;
      *) die "start_run: unknown option $1" ;;
    esac
    shift
  done
  if [[ $join -eq 1 ]] && from_parent_run; then
    [[ "${STARHOP_RUN_BUILD:-}" =~ ^[0-9]+$ && "${STARHOP_RUN_COMMIT:-}" =~ $sha \
       && -n "${STARHOP_RUN_TREE+set}" && -n "${STARHOP_RUN_CHANGES+set}" \
       && "${STARHOP_RUN_ALLOW_DIRTY:-}" =~ ^[01]$ && "${STARHOP_RUN_ALLOW_BRANCH:-}" =~ ^[01]$ ]] \
      || die "the run's values (STARHOP_RUN_*) are incomplete"
    # The fingerprint is empty exactly when the start was clean.
    if [[ -z "$STARHOP_RUN_TREE" ]]; then
      [[ "${STARHOP_RUN_CLEAN:-}" == 1 ]] || die "the run's values (STARHOP_RUN_*) don't agree"
    else
      [[ "${STARHOP_RUN_CLEAN:-}" == 0 ]] || die "the run's values (STARHOP_RUN_*) don't agree"
    fi
    RUN_JOINED=1
  else
    if [[ $join -eq 1 && -n "$(compgen -e STARHOP_RUN_ || true)" ]]; then
      note "ignoring the STARHOP_RUN_* values in the environment: they aren't from the run that started this script"
    fi
    head="$(git -C "$ROOT" rev-parse HEAD)"
    STARHOP_RUN_VERSION="$(marketing_version)"
    STARHOP_RUN_BUILD="$(build_number "$head")"
    STARHOP_RUN_TREE="$(tree_state)"
    STARHOP_RUN_CHANGES="$(uncommitted_changes)"
    # The build number and the fingerprint above must both be about this commit.
    [[ "$(git -C "$ROOT" rev-parse HEAD)" == "$head" ]] || die "HEAD moved while the run was starting; run it again"
    STARHOP_RUN_COMMIT="$head"
    STARHOP_RUN_CLEAN=1
    [[ -z "$STARHOP_RUN_TREE" ]] || STARHOP_RUN_CLEAN=0
    STARHOP_RUN_DIR="$(run_folder "$STARHOP_RUN_VERSION" "$STARHOP_RUN_BUILD" "$STARHOP_RUN_CLEAN")"
    STARHOP_RUN_ALLOW_DIRTY=$allow_dirty
    STARHOP_RUN_ALLOW_BRANCH=$allow_branch
    STARHOP_RUN_OWNER=$$
    export STARHOP_RUN_VERSION STARHOP_RUN_BUILD STARHOP_RUN_COMMIT STARHOP_RUN_CLEAN STARHOP_RUN_DIR \
      STARHOP_RUN_TREE STARHOP_RUN_CHANGES STARHOP_RUN_ALLOW_DIRTY STARHOP_RUN_ALLOW_BRANCH STARHOP_RUN_OWNER
  fi
  version="$STARHOP_RUN_VERSION"
  build="$STARHOP_RUN_BUILD"
  commit="${STARHOP_RUN_COMMIT:0:10}"
  dir="$STARHOP_RUN_DIR"
}

run_folder() {  # run_folder <version> <build> <clean: 1 or 0>
  if [[ "$3" == 1 ]]; then printf '%s/%s-%s\n' "$RELEASE_ROOT" "$1" "$2"
  else printf '%s/%s-%s-dirty\n' "$RELEASE_ROOT" "$1" "$2"; fi
}

# Whether the STARHOP_RUN_* values in the environment belong to the run that started this script: the
# parent process exported them (STARHOP_RUN_OWNER is its PID), and the folder fits the version, build
# number and clean flag. Values left over from another run, or set by hand, don't.
from_parent_run() {
  [[ -n "${STARHOP_RUN_OWNER:-}" && "$STARHOP_RUN_OWNER" == "$PPID" ]] || return 1
  [[ -n "${STARHOP_RUN_VERSION:-}" && -n "${STARHOP_RUN_BUILD:-}" && -n "${STARHOP_RUN_DIR:-}" ]] || return 1
  [[ "$STARHOP_RUN_DIR" == "$(run_folder "$STARHOP_RUN_VERSION" "$STARHOP_RUN_BUILD" "${STARHOP_RUN_CLEAN:-}")" ]]
}

# Whether the tree was clean when the run started (not whether it's clean now).
run_was_clean() { [[ "$STARHOP_RUN_CLEAN" == 1 ]]; }

# tree_state: a fingerprint of the uncommitted changes: tracked files, staged or not, against HEAD, and
# the untracked sources with their content (untracked_sources). It's empty for a clean tree.
tree_state() {
  local status untracked
  status="$(git -C "$ROOT" status --porcelain --untracked-files=no)" || return 1
  untracked="$(untracked_sources)" || return 1
  [[ -n "$status$untracked" ]] || return 0
  { printf '%s\n' "$status"
    git -C "$ROOT" diff --no-ext-diff --no-textconv --no-color --binary HEAD
    printf '%s\n' "$untracked"; } \
    | git -C "$ROOT" hash-object --stdin
}

# untracked_sources: one line per untracked file under App/, Widgets/ or Packages/ that git doesn't ignore: the
# hash of its content, a space, and its path. git's own ignore rules decide what's ignored, so build
# outputs (.build/, .swiftpm/, build/, the generated project and Info.plist) never count. A file that
# can't be read (it went away, or it's a folder such as a nested repo) gets "unreadable" for a hash.
untracked_sources() {
  local path hash
  git -C "$ROOT" ls-files -z --others --exclude-standard -- App Widgets Packages \
    | while IFS= read -r -d '' path; do
        hash="$(git -C "$ROOT" hash-object --no-filters -- "$path" 2>/dev/null)" || hash=unreadable
        printf '%s %s\n' "$hash" "${path//$'\n'/?}"
      done
}

# uncommitted_changes: one line per path with uncommitted changes: its status (2 characters, "??" for
# an untracked source), a 12 character hash of its diff against HEAD or of its content, and the path.
# It only names what changed; tree_state decides whether anything did.
uncommitted_changes() {
  local status untracked line hash
  status="$(git -C "$ROOT" -c core.quotePath=false status --porcelain --untracked-files=no --no-renames)" || return 1
  untracked="$(untracked_sources)" || return 1
  if [[ -n "$status" ]]; then
    while IFS= read -r line; do
      hash="$(git -C "$ROOT" --literal-pathspecs diff --no-ext-diff --no-textconv --no-color --binary HEAD -- "${line:3}" \
        | git -C "$ROOT" hash-object --stdin)" || return 1
      printf '%s %s %s\n' "${line:0:2}" "${hash:0:12}" "${line:3}"
    done <<< "$status"
  fi
  if [[ -n "$untracked" ]]; then
    while IFS= read -r line; do
      hash="${line%% *}"
      printf '?? %s %s\n' "$(printf '%-12.12s' "$hash")" "${line#* }"
    done <<< "$untracked"
  fi
}

# path_names <lines>: the paths in uncommitted_changes lines, as "a, b" (5 at most, then "and 2 more").
path_names() {
  local list line names="" count=0
  list="$(printf '%s\n' "$1" | sed '/^$/d' | cut -c17- | sort -u)" || return 1
  [[ -n "$list" ]] || return 0
  while IFS= read -r line; do
    count=$((count + 1))
    if [[ $count -le 5 ]]; then names="${names:+$names, }$line"; fi
  done <<< "$list"
  if [[ $count -gt 5 ]]; then names="$names and $((count - 5)) more"; fi
  printf '%s\n' "$names"
}

# changed_paths: the paths whose uncommitted changes differ from the start's, named by path_names.
changed_paths() {
  local now
  now="$(uncommitted_changes)" || return 1
  path_names "$(printf '%s\n%s\n' "$STARHOP_RUN_CHANGES" "$now" | sed '/^$/d' | sort | uniq -u)"
}

# check_run <platform> <when> <outcome> [marker]: compares HEAD and the uncommitted changes with the
# run's start. A change stops the run with a message that names it, says <outcome> (what was and
# wasn't uploaded or archived), asks for no edits or commits during a release, and says what to run
# next (next_step). --allow-branch (for HEAD) and --allow-dirty (for files) make it a warning instead.
# With a marker path (a fresh archive's tainted.txt), any change this script has seen is written there
# first, so that archive is never reused.
RUN_SEEN_CHANGE=""
RUN_WARNED=""
check_run() {
  local who="$1" when="$2" outcome="$3" marker="${4:-}" head tree after paths change="" allowed="" stop=0
  head="$(git -C "$ROOT" rev-parse HEAD)"
  tree="$(tree_state)"
  after="$(git -C "$ROOT" rev-parse HEAD)"   # a commit between the two reads must not hide either change
  if [[ "$head" != "$STARHOP_RUN_COMMIT" || "$after" != "$STARHOP_RUN_COMMIT" ]]; then
    change="HEAD moved from $commit to ${after:0:10}"
    if [[ "$STARHOP_RUN_ALLOW_BRANCH" == 1 ]]; then allowed="--allow-branch"; else stop=1; fi
  fi
  if [[ "$tree" != "$STARHOP_RUN_TREE" ]]; then
    paths="$(changed_paths)"
    change="${change:+$change and }files changed${paths:+ ($paths)}"
    if [[ "$STARHOP_RUN_ALLOW_DIRTY" == 1 ]]; then allowed="${allowed:+$allowed and }--allow-dirty"; else stop=1; fi
  fi
  [[ -z "$change" ]] || RUN_SEEN_CHANGE="$change"
  if [[ -n "$marker" && -n "$RUN_SEEN_CHANGE" ]]; then
    printf 'This archive may not match commit %s: %s during the run (%s).\nIt is never reused. The next run archives again.\n' \
      "$STARHOP_RUN_COMMIT" "$RUN_SEEN_CHANGE" "$(date -u +%FT%TZ)" > "$marker"
  fi
  if [[ -z "$change" ]]; then
    # Changed earlier in this run and back as it was now: the archive may still hold the change.
    if [[ -n "$marker" && -n "$RUN_SEEN_CHANGE" ]]; then
      note "$who: warning: $RUN_SEEN_CHANGE earlier in this run. This archive won't be reused."
    fi
    return 0
  fi
  if [[ $stop -eq 1 ]]; then
    local undo=0
    [[ "$tree" == "$STARHOP_RUN_TREE" ]] || undo=1
    die "$who: $change $when. $outcome Don't edit or commit in this checkout while a release runs. $(next_step "$after" "$undo")"
  fi
  if [[ -n "$marker" ]]; then
    note "$who: warning: $change $when. Going on because of $allowed. This archive won't be reused."
  elif [[ "$change" != "$RUN_WARNED" ]]; then
    note "$who: warning: $change $when. Going on because of $allowed."
  fi
  RUN_WARNED="$change"
}

# RUN_RESUME: the command that uploads the platforms still left, once upload-testflight.sh has
# uploaded one. Running the whole release again would send that platform the same build number again,
# which App Store Connect refuses. Empty while nothing is uploaded.
RUN_RESUME=""

# next_step <HEAD now> [undo]: what to do after a stop. With nothing uploaded yet, run it again. With
# some platforms uploaded, the command for the rest, last so it can be copied. If HEAD moved, the rest
# is a new commit, so it also says the build number that gets. With undo 1 (files changed), it says to
# undo or commit the change first, since a run refuses to start with uncommitted changes.
next_step() {
  local number undo="${2:-0}"
  if [[ -z "$RUN_RESUME" ]]; then
    if [[ "$undo" == 1 ]]; then printf 'Undo or commit the change, then run it again.\n'
    else printf 'Run it again.\n'; fi
    return 0
  fi
  if [[ "$1" != "$STARHOP_RUN_COMMIT" ]]; then
    number="$(build_number "$1")" || return 1
    printf 'HEAD is now %s, a new commit, so the rest goes up as build %s. ' "${1:0:10}" "$number"
  fi
  if [[ "$undo" == 1 ]]; then printf 'Undo or commit the change, then run: %s\n' "$RUN_RESUME"
  else printf 'Then run: %s\n' "$RUN_RESUME"; fi
}

# --- App Store Connect API key ---------------------------------------------------------------
#
# ~/.appstoreconnect/lagoonair.env holds ASC_KEY_ID and ASC_ISSUER_ID; the .p8 is in
# ~/.appstoreconnect/private_keys/. It's the same team key as Lagoon Air's (team 8G2SF9YU87, the App
# Manager role). Neither is ever copied, printed or committed.

load_api_key() {
  local env_file="$HOME/.appstoreconnect/lagoonair.env"
  [[ -f "$env_file" ]] || die "missing $env_file (see Tools/release/README.md)"
  # shellcheck source=/dev/null
  source "$env_file"
  [[ -n "${ASC_KEY_ID:-}" && -n "${ASC_ISSUER_ID:-}" ]] || die "ASC_KEY_ID and ASC_ISSUER_ID must be set in $env_file"
  ASC_KEY_PATH="$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8"
  [[ -f "$ASC_KEY_PATH" ]] || die "missing the API key file in ~/.appstoreconnect/private_keys/"
  export ASC_KEY_ID ASC_ISSUER_ID
  # Lets xcodebuild create and download signing certificates and profiles with the key.
  XCODE_AUTH=(
    -allowProvisioningUpdates
    -authenticationKeyPath "$ASC_KEY_PATH"
    -authenticationKeyID "$ASC_KEY_ID"
    -authenticationKeyIssuerID "$ASC_ISSUER_ID"
  )
  ALTOOL_AUTH=(--api-key "$ASC_KEY_ID" --api-issuer "$ASC_ISSUER_ID")
}

# App Store Connect API calls (Tools/release/asc.py makes its own short-lived tokens).
asc() { python3 -I "$RELEASE_TOOLS/asc.py" "$@"; }

# The app record's ID, looked up by bundle ID with asc.py check (read only). No record means Nick
# hasn't made it yet, so nothing may archive: an archive with -allowProvisioningUpdates would register
# the bundle ID itself, and registering it is Nick's step. Needs load_api_key first.
resolve_app_id() {
  local out status=0
  out="$(asc check)" || status=$?
  case "$status" in
    0)
      [[ "$out" =~ ^[0-9]+$ ]] || die "asc.py check didn't print an app ID"
      APP_ID="$out"
      note "app record: id $APP_ID ($BUNDLE_ID)"
      ;;
    2)
      [[ "$out" == "no app record for $BUNDLE_ID" ]] || die "asc.py check stopped with exit 2; see the message above"
      die "no app record for $BUNDLE_ID. Nick registers the App ID and creates the app record first (Tools/release/README.md). Nothing was archived or uploaded"
      ;;
    *)
      die "asc.py check failed; see the message above. Nothing was archived or uploaded"
      ;;
  esac
}

# --- Platforms --------------------------------------------------------------------------------
#
# ios covers iPhone and iPad (one build); macos is the native Mac app. Each function maps our name
# to another tool's.

xcode_destination() {   # for xcodebuild -destination
  case "$1" in ios) echo 'generic/platform=iOS';; macos) echo 'generic/platform=macOS';; esac
}
altool_platform() {     # for altool -t
  case "$1" in ios) echo ios;; macos) echo macos;; esac
}
package_ext() {         # what an App Store Connect export produces
  case "$1" in macos) echo pkg;; *) echo ipa;; esac
}

# expand_platforms <name...>: sets PLATFORMS, with "all" expanded, each name checked and repeats
# dropped. No names means all.
PLATFORMS=()
expand_platforms() {
  local p
  PLATFORMS=()
  [[ $# -gt 0 ]] || set -- all
  for p in "$@"; do
    case "$p" in
      all) add_platform ios; add_platform macos ;;
      ios|macos) add_platform "$p" ;;
      *) die "unknown platform '$p' (use ios, macos or all)" ;;
    esac
  done
}
add_platform() {
  local q
  for q in ${PLATFORMS[@]+"${PLATFORMS[@]}"}; do [[ "$q" == "$1" ]] && return 0; done
  PLATFORMS+=("$1")
}

# first_package <folder>: prints the .ipa or .pkg an export left in it; fails if there's none.
first_package() {
  local f
  for f in "$1"/*.ipa "$1"/*.pkg; do
    if [[ -f "$f" ]]; then printf '%s\n' "$f"; return 0; fi
  done
  return 1
}

generate_project() {
  (cd "$ROOT" && xcodegen generate --spec project.yml --quiet) || die "xcodegen failed"
}
