#!/usr/bin/env bash
# Archives Starhop and exports it for App Store Connect, signed for distribution, per platform.
#
#   Tools/release/archive.sh                  iPhone and iPad, then the Mac (the same as: all)
#   Tools/release/archive.sh ios              iPhone and iPad only (one build)
#   Tools/release/archive.sh macos            the Mac only
#   Tools/release/archive.sh --fresh all      archive again even if this build's archive exists
#   Tools/release/archive.sh --dry-run        print the plan; builds nothing, reads no key, asks Apple nothing
#   Tools/release/archive.sh --allow-dirty    a file changing during the run only warns (see below)
#   Tools/release/archive.sh --allow-branch   HEAD moving during the run only warns
#   Tools/release/archive.sh --store all      a store build (see below); only with Nick's yes for the version
#
# Before anything is built it looks the app record up by bundle ID (asc.py check, read only). No record
# means Nick hasn't made it yet, so it stops there: an archive with -allowProvisioningUpdates would
# register the bundle ID itself, and that's Nick's step.
#
# Signing: the archive signs through the App Store Connect API key. The export signs through the Apple
# Account Xcode is signed in to (Nick, the Account Holder) first, then the key: the key has the App
# Manager role, and only Admin keys may use cloud-managed distribution certificates.
#
# Internal TestFlight only, by default: every export sets testFlightInternalTestingOnly, which keeps the
# build away from external TestFlight and the App Store, and every export is read back (check-build.py
# export) for the TFInternalTestingOnly marker Xcode writes into the app.
# --store (Nick's yes, 2026-11-29, for the 1.0 App Store build) sets it to false instead, so the build can
# be attached to an App Store version, and reads the export back for the opposite: no marker, and the
# option explicitly false. A store build still goes only to App Store Connect; submitting it for App
# Review is a separate yes from Nick, and nothing here does it. Use --store only when Nick has said yes to
# a store build of this version.
#
# Output, in build/release/<version>-<build>/<platform>/ (<version>-<build>-dirty/ when the tree had
# uncommitted changes as the run started: edits to tracked files, or untracked files under App/,
# Widgets/ or Packages/ that git doesn't ignore, since the build compiles those too):
#   Starhop.xcarchive        the archive
#   archive-commit.txt       the clean commit it was made from
#   tainted.txt              only if HEAD or a file changed while it was made
#   app-store/               the exported .ipa (iOS) or .pkg (macOS)
#   Starhop-<platform>-<version>-<build>-dSYMs.zip
# Logs are in that folder's logs/. Nothing is uploaded.
#
# An archive is reused only when the tree is clean, archive-commit.txt names this exact commit, and
# there's no tainted.txt. Otherwise it archives again.
#
# The version, build number, commit and folder are decided once, at the start. Run by
# upload-testflight.sh, it uses the values that script decided (start_run in common.sh). Before and
# after each archive it checks that HEAD and the uncommitted changes are as they were at the start. If
# not, it stops, and an archive made meanwhile gets tainted.txt. Don't edit or commit in this checkout
# while it runs. With --allow-dirty a changed file only warns, and with --allow-branch a moved HEAD only
# warns, as in upload-testflight.sh. Run by upload-testflight.sh, that script's flags apply instead.

source "$(dirname "$0")/common.sh"

fresh=0
dry=0
store=0
names=()
allow=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --fresh) fresh=1; shift ;;
    --dry-run) dry=1; shift ;;
    --store) store=1; shift ;;
    --allow-dirty|--allow-branch) allow+=("$1"); shift ;;
    -h|--help) sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) die "unknown option $1" ;;
    *) names+=("$1"); shift ;;
  esac
done
expand_platforms ${names[@]+"${names[@]}"}

start_run --join ${allow[@]+"${allow[@]}"}   # the values upload-testflight.sh decided, when it runs this script

if [[ $dry -eq 1 ]]; then   # a dry run never touches the key, the project, Xcode, Apple or the disk
  XCODE_AUTH=(-allowProvisioningUpdates "<signing auth: the App Store Connect key, which a dry run doesn't read>")
  say "Starhop $version ($build), commit $commit, for: ${PLATFORMS[*]}$([[ $store -eq 0 ]] || echo ', a STORE build') (DRY RUN: nothing is built, signed or written)"
  note "would look up the app record first: asc check (stops here if there's none)"
else
  load_api_key
  resolve_app_id
  mkdir -p "$dir/logs"
  if ! run_was_clean; then
    changes="$(path_names "$STARHOP_RUN_CHANGES")"
    note "warning: uncommitted changes${changes:+ ($changes)}; this build isn't from a commit (folder $(basename "$dir"))"
  fi
  {
    printf 'version %s\nbuild %s\ncommit %s\napp record %s\n' "$version" "$build" "$STARHOP_RUN_COMMIT" "$APP_ID"
    run_was_clean || printf 'uncommitted changes: yes\n'
    [[ $store -eq 0 ]] || printf 'store build: yes\n'
  } > "$dir/build-info.txt"
  say "Starhop $version ($build), commit $commit, for: ${PLATFORMS[*]}$([[ $store -eq 0 ]] || echo ', a STORE build')"
  generate_project
fi

archive_of()   { printf '%s/%s/%s.xcarchive\n' "$dir" "$1" "$APP_NAME"; }
record_of()    { printf '%s/%s/archive-commit.txt\n' "$dir" "$1"; }   # the clean commit the archive is of
taint_of()     { printf '%s/%s/tainted.txt\n' "$dir" "$1"; }          # the tree changed while it was made
app_of()       { printf '%s/Products/Applications/%s.app\n' "$1" "$APP_NAME"; }
log_of()       { printf '%s/logs/%s-%s.log\n' "$dir" "$1" "$2"; }   # log_of <what> <platform>
start_log()    { printf 'Starhop %s (%s), commit %s: %s\n' "$version" "$build" "$commit" "$2" > "$1"; }

# Prints a command the way a person could paste it, for a dry run.
show() { printf '    $'; printf ' %q' "$@"; printf '\n'; }

# The archive signs for development (automatic signing, Apple Development) before the export re-signs it
# for distribution. Since iCloud sync's entitlements (iCloud, CloudKit, push; project.yml), that needs a
# development provisioning profile for the app, and on the Mac a development profile lists the Macs it
# runs on: -allowProvisioningDeviceRegistration lets xcodebuild register this Mac when the team has none,
# as Xcode does on a first Development build. It does nothing once the Mac is registered.
archive_command() {  # archive_command <platform> <archive> [extra arguments...]: sets ARCHIVE_CMD
  local p="$1" archive="$2"; shift 2
  ARCHIVE_CMD=(xcodebuild archive COMPILER_INDEX_STORE_ENABLE=NO
    -project "$PROJECT" -scheme "$SCHEME" -configuration Release
    -destination "$(xcode_destination "$p")"
    -archivePath "$archive" -derivedDataPath "$RELEASE_DERIVED"
    "$@" -allowProvisioningDeviceRegistration
    MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build")
}

archive_dsyms() {  # archive_dsyms <platform>
  local p="$1" archive zip
  archive="$(archive_of "$p")"
  zip="$dir/$p/$APP_NAME-$p-$version-$build-dSYMs.zip"
  rm -f "$zip"
  if [[ -d "$archive/dSYMs" ]] && [[ -n "$(ls -A "$archive/dSYMs")" ]]; then
    (cd "$archive" && ditto -c -k --keepParent dSYMs "$zip")
  else
    note "$p: warning: the archive has no dSYMs"
  fi
}

# The archived app must be the build that was asked for: bundle ID, marketing version and build number.
check_app() {  # check_app <platform> <archive>
  python3 -I "$RELEASE_TOOLS/check-build.py" app "$(app_of "$2")" \
      --bundle-id "$BUNDLE_ID" --version "$version" --build "$build" \
    || die "$1: this archive isn't $BUNDLE_ID $version ($build); nothing was exported (build folder: ${dir#"$ROOT"/})"
}

# stop_outcome <platform> <before|while>: what a stop before or after archiving leaves, for check_run.
# Run by upload-testflight.sh, nothing has gone up yet. Run on its own, this script never uploads, so it
# says what happened to the archives instead.
archived=""   # the platforms archived and exported so far
stop_outcome() {
  if [[ $RUN_JOINED -eq 1 ]]; then
    if [[ "$2" == before ]]; then echo "Nothing was uploaded."
    else echo "This archive won't be reused. Nothing was uploaded."; fi
  elif [[ "$2" == before ]]; then
    echo "No $1 archive was made in this run.${archived:+ Archived and exported: $archived.}"
  else
    echo "The $1 archive is marked tainted and won't be reused; it wasn't exported."
  fi
}

archive_platform() {  # archive_platform <platform>
  local p="$1" archive log
  archive="$(archive_of "$p")"
  log="$(log_of archive "$p")"
  if [[ $dry -eq 1 ]]; then
    note "$p: would archive into ${archive#"$ROOT"/}, log ${log#"$ROOT"/}"
    archive_command "$p" "$archive" "${XCODE_AUTH[@]}"
    show "${ARCHIVE_CMD[@]}"
    note "$p: then read back: check-build.py app (bundle ID $BUNDLE_ID, version $version, build $build)"
    return
  fi
  check_run "$p" "before archiving" "$(stop_outcome "$p" before)"
  if reusable "$p"; then
    note "$p: reusing the archive of this build"
    check_app "$p" "$archive"
    return
  fi
  rm -rf "$archive" "$(record_of "$p")" "$(taint_of "$p")"
  mkdir -p "$dir/$p"
  note "$p: archiving"
  archive_command "$p" "$archive" "${XCODE_AUTH[@]}"
  start_log "$log" "archive for $p"
  if ! "${ARCHIVE_CMD[@]}" >>"$log" 2>&1; then
    { grep -a 'error:' "$log" | sort -u | tail -n 6 | cut -c1-300 | sed 's/^/    /'; } || true
    die "$p: the archive failed; the full log is $log"
  fi
  # xcodebuild read the files while it ran. If HEAD or a file changed, this archive may not match the
  # commit: it's marked tainted, and the run stops unless that change is allowed.
  check_run "$p" "while archiving" "$(stop_outcome "$p" while)" "$(taint_of "$p")"
  check_app "$p" "$archive"
  archive_dsyms "$p"
  if run_was_clean && [[ ! -f "$(taint_of "$p")" ]]; then
    printf '%s\n' "$STARHOP_RUN_COMMIT" > "$(record_of "$p")"
  fi
}

# reusable <platform>: whether the archive there can be exported again for this run. Only an archive
# of this exact clean commit (archive-commit.txt) that nothing changed under (no tainted.txt) can.
reusable() {
  local p="$1" recorded=""
  [[ $fresh -eq 0 && -d "$(archive_of "$p")" ]] && run_was_clean || return 1
  if [[ -f "$(taint_of "$p")" ]]; then
    note "$p: not reusing the archive there: HEAD or a file changed while it was made"
    return 1
  fi
  if [[ -f "$(record_of "$p")" ]]; then recorded="$(cat "$(record_of "$p")")"; fi
  if [[ "$recorded" != "$STARHOP_RUN_COMMIT" ]]; then
    note "$p: not reusing the archive there: it isn't recorded as commit $commit"
    return 1
  fi
}

# Internal TestFlight only, unless --store. testFlightInternalTestingOnly is Xcode's own export option, and
# Xcode marks the exported app with TFInternalTestingOnly. A store build writes it as false, explicitly,
# so check-build.py can tell a store export from one that merely lost the option.
write_export_options() {  # write_export_options <plist path>
  local internal="<true/>"
  [[ $store -eq 0 ]] || internal="<false/>"
  cat >"$1" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>export</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>signingStyle</key><string>automatic</string>
  <key>uploadSymbols</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>testFlightInternalTestingOnly</key>$internal
</dict>
</plist>
PLIST
}

export_platform() {  # export_platform <platform>
  local p="$1" out="$dir/$1/app-store" options="$dir/$1/ExportOptions-app-store.plist" log archive
  archive="$(archive_of "$p")"
  log="$(log_of export "$p")"
  if [[ $dry -eq 1 ]]; then
    note "$p: would export to ${out#"$ROOT"/}, log ${log#"$ROOT"/}, with these export options:"
    write_export_options /dev/stdout
    note "$p: signing through the Apple Account in Xcode first:"
    show xcodebuild -exportArchive -archivePath "$archive" -exportPath "$out" -exportOptionsPlist "$options" -allowProvisioningUpdates
    note "$p: and if that fails, through the API key:"
    show xcodebuild -exportArchive -archivePath "$archive" -exportPath "$out" -exportOptionsPlist "$options" "${XCODE_AUTH[@]}"
    if [[ $store -eq 0 ]]; then note "$p: then read back: check-build.py export (the package must carry TFInternalTestingOnly)"
    else note "$p: then read back: check-build.py export --store (a store build: no TFInternalTestingOnly)"; fi
    return
  fi
  write_export_options "$options"
  note "$p: exporting"
  start_log "$log" "export for $p"
  # The API key here is an App Manager key, and Apple only lets Admin keys use cloud-managed
  # distribution certificates. So the export signs through the Apple Account that Xcode is signed in
  # to (Nick's, the Account Holder). If that session is gone, it tries the key, which works once the
  # key has the Admin role.
  local attempt ok=0 auth
  for attempt in account key; do
    rm -rf "$out"
    auth=(-allowProvisioningUpdates)
    [[ "$attempt" == key ]] && auth=("${XCODE_AUTH[@]}")
    printf -- '--- signing through the %s\n' "$([[ "$attempt" == account ]] && echo 'Apple Account in Xcode' || echo 'API key')" >>"$log"
    if xcodebuild -exportArchive \
         -archivePath "$archive" \
         -exportPath "$out" \
         -exportOptionsPlist "$options" \
         "${auth[@]}" >>"$log" 2>&1; then
      if [[ "$attempt" == account ]]; then note "$p: signed through the Apple Account in Xcode"
      else note "$p: signed through the API key"; fi
      ok=1
      break
    fi
  done
  if [[ $ok -eq 0 ]]; then
    { grep -a 'error:' "$log" | sort -u | tail -n 6 | cut -c1-300 | sed 's/^/    /'; } || true
    die "$p: the export failed with both the Apple Account in Xcode and the API key; see $log"
  fi
  local package
  package="$(first_package "$out")" || die "$p: the export made no .ipa or .pkg; see $log"
  local mode=()
  [[ $store -eq 0 ]] || mode=(--store)
  python3 -I "$RELEASE_TOOLS/check-build.py" export "$package" --bundle-id "$BUNDLE_ID" --build "$build" ${mode[@]+"${mode[@]}"} \
    || die "$p: the export isn't $([[ $store -eq 0 ]] && echo 'internal testing only' || echo 'a store build') or isn't this build; do not upload it ($package)"
}

for p in "${PLATFORMS[@]}"; do
  archive_platform "$p"
  export_platform "$p"
  archived="${archived:+$archived, }$p"
done

if [[ $dry -eq 1 ]]; then
  say "Dry run done: nothing was built, signed, exported or written."
  exit 0
fi
say "Done: $dir"
for p in "${PLATFORMS[@]}"; do
  for f in "$dir/$p/app-store"/*.ipa "$dir/$p/app-store"/*.pkg "$dir/$p"/*-dSYMs.zip; do
    if [[ -e "$f" ]]; then note "${f#"$ROOT"/}  ($(du -h "$f" | cut -f1 | tr -d ' '))"; fi
  done
done
