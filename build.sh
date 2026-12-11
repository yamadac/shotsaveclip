#!/bin/bash
# Builds ShotSaveClip.app with the Swift compiler alone (no Xcode project needed).
#
#   ./build.sh              build/ShotSaveClip.app for this Mac
#   ./build.sh --universal  same, for Apple silicon and Intel
#   ./build.sh --check      build and run the self-check
#   ./build.sh --install    build, then replace the copy in ~/Applications and start it
#
# Signing: $SIGN_ID if set, else the certificate made by make_cert.sh, else ad-hoc.
# With an ad-hoc signature macOS treats every rebuild as a new app, so the Screen
# Recording permission has to be granted again after each build.
set -euo pipefail

cd "$(dirname "$0")"
APP_NAME="ShotSaveClip"
BUNDLE_ID="io.github.yamadac.shotsaveclip"
CERT_NAME="ShotSaveClip Local Signing"
MIN_MACOS="13.0"
APP="build/${APP_NAME}.app"
SWIFT_FLAGS=(-O -swift-version 5)

UNIVERSAL=0
CHECK=0
INSTALL=0
for arg in "$@"; do
  case "$arg" in
    --universal) UNIVERSAL=1 ;;
    --check) CHECK=1 ;;
    --install) INSTALL=1 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

mkdir -p build

if [[ "$CHECK" == 1 ]]; then
  # The developer tool is the app's sources with its own entry point.
  TOOL_SOURCES=()
  for file in Sources/*.swift; do
    [[ "$file" == "Sources/main.swift" ]] || TOOL_SOURCES+=("$file")
  done
  swiftc "${SWIFT_FLAGS[@]}" -target "$(uname -m)-apple-macosx${MIN_MACOS}" \
    "${TOOL_SOURCES[@]}" Tools/DevTool/main.swift -o build/devtool
  ./build/devtool check
fi

compile() { # <arch> <output>
  swiftc "${SWIFT_FLAGS[@]}" -target "$1-apple-macosx${MIN_MACOS}" Sources/*.swift -o "$2"
}

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

if [[ "$UNIVERSAL" == 1 ]]; then
  compile arm64 build/${APP_NAME}-arm64
  compile x86_64 build/${APP_NAME}-x86_64
  lipo -create build/${APP_NAME}-arm64 build/${APP_NAME}-x86_64 -output "$APP/Contents/MacOS/${APP_NAME}"
  rm -f build/${APP_NAME}-arm64 build/${APP_NAME}-x86_64
else
  compile "$(uname -m)" "$APP/Contents/MacOS/${APP_NAME}"
fi

if [[ -z "${SIGN_ID:-}" ]]; then
  # An identity is a certificate together with its private key; the certificate alone cannot sign.
  if security find-identity -p codesigning | grep -qF "\"${CERT_NAME}\""; then
    SIGN_ID="$CERT_NAME"
  else
    SIGN_ID="-"
  fi
fi
codesign --force --sign "$SIGN_ID" --identifier "$BUNDLE_ID" "$APP"
codesign --verify --strict "$APP"
echo "built: ${APP} (signed with: ${SIGN_ID})"

if [[ "$INSTALL" == 1 ]]; then
  DEST="$HOME/Applications/${APP_NAME}.app"
  NEW="$HOME/Applications/.${APP_NAME}.app.new"
  OLD="$HOME/Applications/.${APP_NAME}.app.old"
  mkdir -p "$HOME/Applications"

  # If the app is missing but a set-aside copy exists, an earlier run was cut off
  # in the middle of the swap: put the previous copy back.
  restore_previous() {
    if [[ ! -e "$DEST" && -e "$OLD" ]]; then
      mv "$OLD" "$DEST"
      echo "The previous copy was put back." >&2
    fi
  }
  restore_previous

  # 1) Stage the new copy next to the destination and verify it. Nothing is lost if this fails.
  rm -rf "$NEW"
  cp -R "$APP" "$NEW"
  codesign --verify --strict "$NEW"

  # 2) Ask the running copy to quit (this also stops a capture in progress) and wait for it.
  if pgrep -x "$APP_NAME" >/dev/null; then
    osascript -e "tell application id \"${BUNDLE_ID}\" to quit" >/dev/null 2>&1 || true
    for _ in $(seq 1 50); do
      pgrep -x "$APP_NAME" >/dev/null || break
      sleep 0.1
    done
    if pgrep -x "$APP_NAME" >/dev/null; then
      rm -rf "$NEW"
      echo "The running copy did not quit; nothing was replaced. Quit it from its menu and run this again." >&2
      exit 1
    fi
  fi

  # 3) Swap, keeping the old copy until the new one is in place. If anything stops
  #    the script in between, the trap puts the old copy back.
  trap 'restore_previous; rm -rf "$NEW"' EXIT
  trap 'exit 130' INT TERM
  rm -rf "$OLD"
  if [[ -e "$DEST" ]]; then mv "$DEST" "$OLD"; fi
  mv "$NEW" "$DEST"
  trap - EXIT INT TERM
  rm -rf "$OLD"
  open "$DEST"
  echo "installed: $DEST"
fi
