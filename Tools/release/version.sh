#!/usr/bin/env bash
# The version every release build gets, the same for iPhone, iPad and Mac.
#
#   Tools/release/version.sh              0.1.0 (57), plus the commit and where each number comes from
#   Tools/release/version.sh build        57
#   Tools/release/version.sh marketing    0.1.0
#   Tools/release/version.sh set 0.2.0    sets MARKETING_VERSION in project.yml (commit it after)
#
# The marketing version is MARKETING_VERSION in project.yml. The build number is the number of
# commits on HEAD: it goes up by one with every commit that lands on main, needs no file to bump, and
# the same commit always gets the same number. BUILD_NUMBER=<n> replaces it for one run. The release
# scripts pass both to xcodebuild, so every platform's Info.plist carries them.

source "$(dirname "$0")/common.sh"

case "${1:-}" in
  -h|--help) sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  "")
    version="$(marketing_version)"
    build="$(build_number)"
    commit="$(git_commit)"
    printf '%s (%s)\n' "$version" "$build"
    note "commit $commit$(tree_is_clean || echo ', with uncommitted changes')"
    note "marketing version: MARKETING_VERSION in project.yml"
    if [[ -n "${BUILD_NUMBER:-}" ]]; then note "build number: the BUILD_NUMBER override"
    else note "build number: commits on HEAD"; fi
    ;;
  marketing) marketing_version ;;
  build)     build_number ;;
  set)
    new="${2:-}"
    [[ "$new" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]] || die "usage: version.sh set <major.minor.patch>, for example 0.2.0"
    sed -i '' -E "s/^( *MARKETING_VERSION: *)\"?[0-9][0-9.]*\"?/\1\"$new\"/" "$ROOT/project.yml"
    now="$(marketing_version)"
    [[ "$now" == "$new" ]] || die "could not update MARKETING_VERSION in project.yml"
    say "Marketing version is now $new. Commit project.yml and land it on main."
    ;;
  *) die "usage: version.sh [build | marketing | set <version>]" ;;
esac
