#!/usr/bin/env bash
# Builds the release installers in build/out:
#   Sneck-<version>.dmg, Sneck-<version>.zip and SHA256SUMS.txt
#
# Signs ad hoc unless APPLE_SIGNING_IDENTITY names a Developer ID certificate in the keychain.
# With APPLE_ID, APPLE_PASSWORD and APPLE_TEAM_ID set too, it also notarizes.
set -euo pipefail
cd "$(dirname "$0")/.."

version="$(scripts/version.sh)"
identity="${APPLE_SIGNING_IDENTITY:--}"
out=build/out
app=build/release/Build/Products/Release/Sneck.app
rm -rf "$out"
mkdir -p "$out"

xcodegen generate --quiet
xcodebuild -project Sneck.xcodeproj -scheme Sneck -configuration Release -derivedDataPath build/release \
  -destination "generic/platform=macOS" CODE_SIGNING_ALLOWED=NO -quiet build

helper="$app/Contents/Library/HelperTools/io.github.dbarobin.sneck.helper"
for binary in "$app/Contents/MacOS/Sneck" "$helper"; do
  archs=" $(lipo -archs "$binary") "
  [[ "$archs" == *" arm64 "* && "$archs" == *" x86_64 "* ]] || { echo "not universal: $binary" >&2; exit 1; }
done

# Inside out: the signature of the app covers the helper.
options=(--force --options runtime --sign "$identity")
[[ "$identity" == - ]] || options+=(--timestamp)
codesign "${options[@]}" --identifier io.github.dbarobin.sneck.helper "$helper"
codesign "${options[@]}" --entitlements App/Sneck.entitlements "$app"
codesign --verify --deep --strict "$app"

notarize() {
  xcrun notarytool submit "$1" --apple-id "$APPLE_ID" --password "$APPLE_PASSWORD" --team-id "$APPLE_TEAM_ID" --wait
}
notarizing=false
[[ "$identity" == - || -z "${APPLE_ID:-}" ]] || notarizing=true

if $notarizing; then
  ditto -c -k --keepParent "$app" build/notarize.zip
  notarize build/notarize.zip
  xcrun stapler staple "$app"
fi
ditto -c -k --keepParent "$app" "$out/Sneck-$version.zip"

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/Sneck.app"
ln -s /Applications "$stage/Applications"
hdiutil create -volname "Sneck $version" -srcfolder "$stage" -fs HFS+ -format UDZO -ov -quiet "$out/Sneck-$version.dmg"
if $notarizing; then
  codesign --sign "$identity" --timestamp "$out/Sneck-$version.dmg"
  notarize "$out/Sneck-$version.dmg"
  xcrun stapler staple "$out/Sneck-$version.dmg"
fi

(cd "$out" && shasum -a 256 Sneck-* > SHA256SUMS.txt && cat SHA256SUMS.txt)
