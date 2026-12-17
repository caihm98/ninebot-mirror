#!/usr/bin/env bash
# Build unsigned NinebotDash + NinebotMirror IPAs on macOS (standalone mirror app embeds its
# ReplayKit broadcast extension).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

python3 Tools/generate_xcodeproj.py

for scheme in NinebotDash NinebotMirror; do
  xcodebuild \
    -project NinebotDash.xcodeproj \
    -scheme "$scheme" \
    -configuration Release \
    -sdk iphoneos \
    -destination "generic/platform=iOS" \
    -derivedDataPath build \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" \
    build
done

PRODUCTS="build/Build/Products/Release-iphoneos"
MIRROR_VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" StandaloneMirrorApp/Info.plist)
MIRROR_BUILD=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" StandaloneMirrorApp/Info.plist)
MIRROR_IPA_NAME="NinebotMirror-${MIRROR_VERSION}-build${MIRROR_BUILD}-unsigned.ipa"

if [[ ! -d "${PRODUCTS}/NinebotMirror.app/PlugIns/NinebotMirrorBroadcast.appex" ]]; then
  echo "error: missing embedded ReplayKit extension at ${PRODUCTS}/NinebotMirror.app/PlugIns/NinebotMirrorBroadcast.appex" >&2
  exit 1
fi

rm -rf Payload "dist/${MIRROR_IPA_NAME}" "dist/${MIRROR_IPA_NAME}.sha256"
mkdir -p Payload dist
cp -R "${PRODUCTS}/NinebotMirror.app" Payload/
zip -qry "dist/${MIRROR_IPA_NAME}" Payload
shasum -a 256 "dist/${MIRROR_IPA_NAME}" > "dist/${MIRROR_IPA_NAME}.sha256"

echo "Built standalone mirror app: ${ROOT}/dist/${MIRROR_IPA_NAME}"
cat "dist/${MIRROR_IPA_NAME}.sha256"
echo "Original virtual-dashboard app was also built at: ${PRODUCTS}/NinebotDash.app"
