#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
BUILD="$PWD/build"
OUT="$BUILD/release"
NAME="Textream Custom"
ID=com.omerxx.textream.custom
PRODUCTS="$BUILD/Derived/Build/Products/Release"
APP="$PRODUCTS/$NAME.app"
SHA=$(git rev-parse --short=12 HEAD)
VERSION=$(awk '/MARKETING_VERSION = / {gsub(/;/,"",$3); print $3; exit}' Textream.xcodeproj/project.pbxproj)
if [[ ${GITHUB_REF_TYPE:-} == tag ]]; then
  VERSION=${GITHUB_REF_NAME#v}
fi
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo 'Expected vX.Y.Z'; exit 1; }
NUMBER=${GITHUB_RUN_NUMBER:-1}
BASE="Textream-Custom-$VERSION-$NUMBER-$SHA-arm64"
rm -rf "$OUT"
mkdir -p "$OUT" "$BUILD"

xcodebuild build -project Textream.xcodeproj -scheme Textream -configuration Release \
  -derivedDataPath "$BUILD/Derived" -destination 'generic/platform=macOS' \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$NUMBER" -quiet

plutil -replace CustomCommit -string "$SHA" "$APP/Contents/Info.plist"
SIGN=(--force --sign "${SIGNING_IDENTITY:--}")
if [[ -n "${SIGNING_IDENTITY:-}" ]]; then
  SIGN+=(--options runtime --timestamp)
fi
while IFS= read -r -d '' code; do
  codesign "${SIGN[@]}" "$code"
done < <(find "$APP/Contents/Frameworks" -depth \
  \( -type d -name '*.framework' -o -type f -name '*.dylib' \) -print0)
codesign "${SIGN[@]}" --generate-entitlement-der \
  --entitlements Textream/Textream-DeveloperID.entitlements "$APP"

validate() {
  local app="$1" plist="$1/Contents/Info.plist" exe="$1/Contents/MacOS/$NAME"
  plutil -lint "$plist"
  [[ $(plutil -extract CFBundleIdentifier raw "$plist") == "$ID" ]]
  [[ $(plutil -extract CFBundleDisplayName raw "$plist") == "$NAME" ]]
  [[ $(plutil -extract CFBundleExecutable raw "$plist") == "$NAME" ]]
  [[ $(plutil -extract CFBundleShortVersionString raw "$plist") == "$VERSION" ]]
  [[ $(plutil -extract CFBundleVersion raw "$plist") == "$NUMBER" ]]
  [[ $(plutil -extract CustomCommit raw "$plist") == "$SHA" ]]
  for key in NSMicrophoneUsageDescription NSSpeechRecognitionUsageDescription NSAppleEventsUsageDescription; do
    [[ -n $(plutil -extract "$key" raw "$plist") ]]
  done
  [[ -x "$exe" && $(lipo -archs "$exe") == arm64 ]]
  [[ -x "$app/Contents/Frameworks/CTranscribe.framework/CTranscribe" ]]
  codesign --verify --deep --strict --verbose=2 "$app"
  codesign -d --entitlements - --xml "$app" 2>/dev/null | python3 -c \
    'import plistlib,sys; sys.exit(plistlib.loads(sys.stdin.buffer.read()).get("com.apple.security.device.audio-input") is not True)'
}
validate "$APP"
work=$(mktemp -d)
cleanup() {
  hdiutil detach "$work/mount" -quiet 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT
mkdir "$work/stage" "$work/mount"
ditto "$APP" "$work/stage/$NAME.app"
ln -s /Applications "$work/stage/Applications"
cd "$OUT"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$BASE.zip"
ditto -x -k "$BASE.zip" "$work/unzip"
validate "$work/unzip/$NAME.app"
hdiutil create -volname "$NAME" -srcfolder "$work/stage" -format UDZO "$BASE.dmg" -quiet
if [[ -n "${SIGNING_IDENTITY:-}" ]]; then
  codesign "${SIGN[@]}" --identifier "$ID.dmg" "$BASE.dmg"
fi
hdiutil verify "$BASE.dmg" -quiet
hdiutil attach "$BASE.dmg" -nobrowse -readonly -mountpoint "$work/mount" -quiet
validate "$work/mount/$NAME.app"
shasum -a 256 "$BASE.dmg" "$BASE.zip" | tee SHA256SUMS
