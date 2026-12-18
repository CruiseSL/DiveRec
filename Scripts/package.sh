#!/bin/bash
# Package the tested app. Optional signing and notarization use existing Keychain credentials.
set -euo pipefail
cd "$(dirname "$0")/.."
app=build/DiveRec.app
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
dmg="build/DiveRec-$version-arm64.dmg"
codesign --verify --deep --strict "$app"
stage="$(mktemp -d "$PWD/.work/disk.XXXXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
ditto --noextattr --noqtn "$app" "$stage/DiveRec.app"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -ov -volname "DiveRec $version" -srcfolder "$stage" -fs HFS+ -format UDZO "$dmg"
if [[ -n "${SIGN_IDENTITY:-}" && "$SIGN_IDENTITY" != "-" ]]; then
  codesign --verify --deep --strict --test-requirement='anchor apple generic' "$app"
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$dmg"
  if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    xcrun notarytool submit "$dmg" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$dmg"
    xcrun stapler validate "$dmg"
  fi
elif [[ -n "${NOTARY_PROFILE:-}" ]]; then
  echo "Notarization requires a Developer ID signature." >&2
  exit 1
else
  echo "Ad hoc app signature. This DMG has not been notarized."
fi
hdiutil verify "$dmg"
shasum -a 256 "$dmg"
