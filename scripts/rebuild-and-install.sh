#!/bin/zsh
# Rebuilds ClaudeUsageHelper.app with a fresh provisioning profile and reinstalls it
# in /Applications. Free Apple Personal Team profiles expire every 7 days, so this
# is run by ~/Library/LaunchAgents/com.doranyakovi.claudeusage.rebuilder.plist on a
# 6-day cadence. Safe to run by hand any time.

set -euo pipefail

# Project root: injected via the launchd plist's PROJECT_DIR env var for the
# deployed copy of this script (which lives outside the repo); otherwise derived
# from this script's own location when run from inside the cloned source tree.
if [[ -z "${PROJECT_DIR:-}" ]]; then
  _src_root="${0:A:h:h}"   # scripts/<this script> -> project root
  if [[ -f "${_src_root}/project.yml" ]]; then
    PROJECT_DIR="${_src_root}"
  else
    print -- "ERROR: PROJECT_DIR is not set and this script isn't running from the source tree." >&2
    print -- "       Run scripts/rebuild-and-install.sh from the cloned repo, or export PROJECT_DIR." >&2
    exit 1
  fi
fi

SCHEME="ClaudeUsageHelper"
APP_NAME="ClaudeUsageHelper.app"
INSTALL_PATH="/Applications/${APP_NAME}"
DERIVED="${PROJECT_DIR}/.build-release"
BUILT_APP="${DERIVED}/Build/Products/Release/${APP_NAME}"
LOG_DIR="${HOME}/Library/Logs"
STAMP_FILE="${HOME}/Library/Application Support/ClaudeUsageHelper/last-rebuild.txt"

mkdir -p "${LOG_DIR}" "$(dirname "${STAMP_FILE}")"

log() { print -- "[$(date '+%Y-%m-%d %H:%M:%S')] $*"; }

log "rebuild start (project: ${PROJECT_DIR})"

if [[ ! -d "${PROJECT_DIR}" ]]; then
  log "ERROR: project dir not found"
  exit 1
fi

cd "${PROJECT_DIR}"

# Regenerate xcodeproj from project.yml if xcodegen is on PATH and yml is newer.
if command -v xcodegen >/dev/null 2>&1; then
  if [[ project.yml -nt ClaudeUsageWidget.xcodeproj/project.pbxproj ]]; then
    log "project.yml changed -> xcodegen generate"
    xcodegen generate
  fi
fi

# Signing uses Automatic + -allowProvisioningUpdates, so xcodebuild picks the
# Apple ID signed into Xcode. If that account has more than one team, export
# DEVELOPMENT_TEAM=<TEAMID> to disambiguate; otherwise it's auto-selected.
TEAM_ARG=()
if [[ -n "${DEVELOPMENT_TEAM:-}" ]]; then
  TEAM_ARG=(DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM}")
  log "using DEVELOPMENT_TEAM=${DEVELOPMENT_TEAM}"
fi

log "xcodebuild Release -allowProvisioningUpdates"
xcodebuild \
  -project ClaudeUsageWidget.xcodeproj \
  -scheme "${SCHEME}" \
  -configuration Release \
  -derivedDataPath "${DERIVED}" \
  -allowProvisioningUpdates \
  "${TEAM_ARG[@]}" \
  build

if [[ ! -d "${BUILT_APP}" ]]; then
  log "ERROR: built app not found at ${BUILT_APP}"
  exit 1
fi

# Sanity check: provisioning profile must be valid for at least 1 more day.
PROFILE="${BUILT_APP}/Contents/embedded.provisionprofile"
if [[ -f "${PROFILE}" ]]; then
  EXPIRY=$(security cms -D -i "${PROFILE}" 2>/dev/null | plutil -extract ExpirationDate raw -)
  EXPIRY_EPOCH=$(date -j -f "%Y-%m-%dT%H:%M:%SZ" "${EXPIRY}" +%s 2>/dev/null || echo 0)
  NOW_EPOCH=$(date +%s)
  REMAINING=$(( (EXPIRY_EPOCH - NOW_EPOCH) / 86400 ))
  log "new profile expires ${EXPIRY} (${REMAINING}d remaining)"
  if (( REMAINING < 1 )); then
    log "ERROR: fresh profile already expiring; aborting install"
    exit 1
  fi
fi

log "stop running helper (if any)"
pkill -x ClaudeUsageHelper 2>/dev/null || true
sleep 1

log "install -> ${INSTALL_PATH}"
rm -rf "${INSTALL_PATH}"
cp -R "${BUILT_APP}" "${INSTALL_PATH}"

log "relaunch"
open -a "${INSTALL_PATH}"

print -- "$(date '+%Y-%m-%dT%H:%M:%S%z')\t${EXPIRY:-unknown}" > "${STAMP_FILE}"
log "done. stamp written to ${STAMP_FILE}"
