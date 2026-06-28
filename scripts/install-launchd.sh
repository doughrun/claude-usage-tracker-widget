#!/bin/zsh
# Deploys the auto-rebuilder launchd agent.
#
# The build script and plist live in this project for source control, but they
# can't run *from* ~/Documents — macOS TCC blocks launchd-spawned shells from
# loading scripts inside protected user folders (Documents, Desktop, Downloads).
# So this installer copies them to non-protected locations and (re)loads the agent:
#   script -> ~/Library/Application Support/ClaudeUsageHelper/scripts/
#   plist  -> ~/Library/LaunchAgents/
#
# Run this any time you edit either source file.

set -euo pipefail

HERE="${0:A:h}"
PROJECT_ROOT="${HERE:h}"   # scripts/ -> repo root
SUPPORT_DIR="${HOME}/Library/Application Support/ClaudeUsageHelper/scripts"
LAUNCHD_DIR="${HOME}/Library/LaunchAgents"
LABEL="com.doranyakovi.claudeusage.rebuilder"
DEPLOYED_PLIST="${LAUNCHD_DIR}/${LABEL}.plist"

mkdir -p "${SUPPORT_DIR}" "${LAUNCHD_DIR}"

print -- "==> deploying script"
cp "${HERE}/rebuild-and-install.sh" "${SUPPORT_DIR}/rebuild-and-install.sh"
chmod +x "${SUPPORT_DIR}/rebuild-and-install.sh"

print -- "==> deploying plist (substituting HOME + project path)"
sed -e "s|__HOME__|${HOME}|g" -e "s|__PROJECT_DIR__|${PROJECT_ROOT}|g" \
  "${HERE}/${LABEL}.plist" > "${DEPLOYED_PLIST}"
plutil -lint "${DEPLOYED_PLIST}" >/dev/null

print -- "==> reloading launchd agent"
launchctl bootout "gui/$(id -u)/${LABEL}" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "${DEPLOYED_PLIST}"

print -- "==> done"
print -- "    next runs every 6 days; logs at ~/Library/Logs/claudeusage-rebuilder.log"
print -- "    last rebuild stamp: ~/Library/Application Support/ClaudeUsageHelper/last-rebuild.txt"
print -- "    to disable:         launchctl bootout gui/$(id -u)/${LABEL}"
print -- "    to run now:         launchctl kickstart -k gui/$(id -u)/${LABEL}"
