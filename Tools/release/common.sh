#!/usr/bin/env bash
# Shared setup for the Tools/release scripts. Sourced by them; not run on its own.
#
# Facts about the app, the version and build number, the App Store Connect API key, the app record
# lookup, and the per-platform names that xcodebuild and altool each use. Every release output goes
# to build/release/<version>-<build>/ (gitignored).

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

build_number() {
  if [[ -n "${BUILD_NUMBER:-}" ]]; then
    [[ "$BUILD_NUMBER" =~ ^[0-9]+$ ]] || die "BUILD_NUMBER is digits only (got '$BUILD_NUMBER')"
    printf '%s\n' "$BUILD_NUMBER"
  else
    git -C "$ROOT" rev-list --count HEAD
  fi
}

git_commit()     { git -C "$ROOT" rev-parse --short=10 HEAD; }
tree_is_clean()  { [[ -z "$(git -C "$ROOT" status --porcelain --untracked-files=no)" ]]; }

# build/release/<version>-<build>; a checkout with uncommitted changes gets its own "-dirty" folder
# so it never mixes with a clean build of the same commit.
release_dir() {
  local dir version build
  version="$(marketing_version)" || return 1
  build="$(build_number)" || return 1
  dir="$RELEASE_ROOT/$version-$build"
  tree_is_clean || dir="$dir-dirty"
  printf '%s\n' "$dir"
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
