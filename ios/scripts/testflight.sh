#!/usr/bin/env bash
# Archive Pozzy and upload it to TestFlight (internal testing only, no App Review).
#
#   ios/scripts/testflight.sh            archive, export and upload
#   UPLOAD=0 ios/scripts/testflight.sh   archive and export an .ipa only (signing check)
#
# Needs ios/Config/Secrets.xcconfig. Signing and upload use an App Store Connect API key when
# these are set (keep the .p8 outside the repo):
#   ASC_KEY_ID      key id from App Store Connect > Users and Access > Integrations
#   ASC_ISSUER_ID   issuer id on the same page
#   ASC_KEY_PATH    path to AuthKey_<id>.p8
# Without them xcodebuild uses the Apple ID signed in to Xcode.
# Each run gets a fresh build number (yyyymmddHHMM) so App Store Connect accepts it.
set -euo pipefail
cd "$(dirname "$0")/.."

[[ -f Config/Secrets.xcconfig ]] || { echo "Missing ios/Config/Secrets.xcconfig (copy Secrets.example.xcconfig)"; exit 1; }

BUILD_NUMBER="${BUILD_NUMBER:-$(date +%Y%m%d%H%M)}"
OUT="build/release"
ARCHIVE="$OUT/Pozzy-$BUILD_NUMBER.xcarchive"
EXPORT="$OUT/export-$BUILD_NUMBER"
mkdir -p "$OUT"

AUTH=()
if [[ -n "${ASC_KEY_ID:-}" ]]; then
  : "${ASC_ISSUER_ID:?ASC_ISSUER_ID is not set}" "${ASC_KEY_PATH:?ASC_KEY_PATH is not set}"
  AUTH=(-authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
fi

OPTIONS="scripts/ExportOptions.plist"
if [[ "${UPLOAD:-1}" == "0" ]]; then
  OPTIONS="$OUT/ExportOptions-local.plist"
  sed 's#<string>upload</string>#<string>export</string>#' scripts/ExportOptions.plist > "$OPTIONS"
fi

echo "Archiving build $BUILD_NUMBER"
xcodebuild -project Pozzy.xcodeproj -scheme Pozzy -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  -allowProvisioningUpdates ${AUTH[@]+"${AUTH[@]}"} \
  archive

echo "Exporting"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$EXPORT" \
  -exportOptionsPlist "$OPTIONS" \
  -allowProvisioningUpdates ${AUTH[@]+"${AUTH[@]}"}

if [[ "${UPLOAD:-1}" == "0" ]]; then
  echo "Exported to ios/$EXPORT (not uploaded)."
else
  echo "Uploaded build $BUILD_NUMBER. It appears in TestFlight once Apple has processed it, usually within 15 minutes."
fi
