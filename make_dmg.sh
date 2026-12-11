#!/bin/bash
# Packs a release: build/ShotSaveClip.dmg with the universal app and a link to /Applications.
#
#   ./make_dmg.sh
#
# The app inside is signed the same way build.sh signs it. A release should always be
# signed with the same certificate: macOS ties the Screen Recording permission to the
# signature, so a copy signed differently makes every user grant it again. An ad-hoc
# signature changes with every build, so this script refuses it unless ALLOW_ADHOC=1.
set -euo pipefail

cd "$(dirname "$0")"
APP_NAME="ShotSaveClip"
APP="build/${APP_NAME}.app"
DMG="build/${APP_NAME}.dmg"

./build.sh --universal --check

if codesign -dv "$APP" 2>&1 | grep -q '^Signature=adhoc'; then
  if [[ "${ALLOW_ADHOC:-0}" != 1 ]]; then
    echo "The app is ad-hoc signed. Run ./make_cert.sh first (or set SIGN_ID), or set ALLOW_ADHOC=1 to pack it anyway." >&2
    exit 1
  fi
  echo "warning: packing an ad-hoc signed app" >&2
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)"
# The work folder sits inside build/, on the same volume as the final image, so that
# putting the image in place is a rename: it either happens completely or not at all.
WORK="$PWD/$(mktemp -d "build/.dmg-work.XXXXXX")"
MOUNT="$WORK/mount"
MOUNTED=0
cleanup() {
  if [[ "$MOUNTED" == 1 ]] && ! hdiutil detach "$MOUNT" -quiet; then
    # Deleting through a mounted image would fail halfway; leave it for the developer to eject.
    echo "Could not unmount ${MOUNT}. Eject it, then delete ${WORK}." >&2
    return
  fi
  rm -rf "$WORK"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

mkdir "$WORK/stage" "$MOUNT"
cp -R "$APP" "$WORK/stage/"
ln -s /Applications "$WORK/stage/Applications"

# Made in the work folder and renamed into place only after it passes the checks below,
# so a failed run leaves the previous image as it was and never a half-made one.
hdiutil create -quiet -volname "${APP_NAME} ${VERSION}" -srcfolder "$WORK/stage" \
  -fs HFS+ -format UDZO "$WORK/${APP_NAME}.dmg"

# Check what a user will actually get: mount the image and inspect the copy inside it.
hdiutil verify -quiet "$WORK/${APP_NAME}.dmg"
hdiutil attach "$WORK/${APP_NAME}.dmg" -quiet -readonly -nobrowse -mountpoint "$MOUNT"
MOUNTED=1
PACKED="$MOUNT/${APP_NAME}.app"
codesign --verify --strict "$PACKED"
ARCHS="$(lipo -archs "$PACKED/Contents/MacOS/${APP_NAME}")"
for arch in arm64 x86_64; do
  if [[ " $ARCHS " != *" $arch "* ]]; then
    echo "The packed app lacks ${arch} (found: ${ARCHS})." >&2
    exit 1
  fi
done
if [[ ! -L "$MOUNT/Applications" ]]; then
  echo "The image lacks the link to /Applications." >&2
  exit 1
fi
if ! hdiutil detach "$MOUNT" -quiet; then
  echo "Could not unmount the image after checking it; ${DMG} was not replaced." >&2
  exit 1
fi
MOUNTED=0

mv -f "$WORK/${APP_NAME}.dmg" "$DMG"
echo "packed: ${DMG} (version ${VERSION}, ${ARCHS})"
shasum -a 256 "$DMG"
