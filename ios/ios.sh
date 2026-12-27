#!/usr/bin/env bash
set -euo pipefail

IOS_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$IOS_DIR"

ensure_project() {
  xcodegen generate --spec project.yml
}

archive() {
  local build=${1:?build number}
  ensure_project
  local auth=()
  if [[ -n "${ASC_KEY_PATH:-}" ]]; then
    auth=(-authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
  fi
  rm -rf build/KeyFit.xcarchive build/export
  xcodebuild -project KeyFit.xcodeproj -scheme KeyFit -configuration Release \
    -destination "generic/platform=iOS" -archivePath build/KeyFit.xcarchive \
    -allowProvisioningUpdates ${auth[@]+"${auth[@]}"} CURRENT_PROJECT_VERSION="$build" archive
  xcodebuild -exportArchive -archivePath build/KeyFit.xcarchive -exportOptionsPlist ExportOptions.plist \
    -exportPath build/export -allowProvisioningUpdates ${auth[@]+"${auth[@]}"}
  ls -la build/export
}

case "${1:-}" in
  project) ensure_project ;;
  archive) shift; archive "$@" ;;
  *) echo "Usage: ios/ios.sh [project|archive <build>]"; exit 1 ;;
esac
