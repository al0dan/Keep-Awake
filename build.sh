#!/bin/bash
# Builds Keep Awake into "build/Keep Awake.app".
# Usage:
#   ./build.sh            build only
#   ./build.sh --install  build, install to ~/Applications/Keep Awake.app and launch it
set -euo pipefail

cd "$(dirname "$0")"

APP_NAME="Keep Awake"
EXEC_NAME="KeepAwake"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"

if ! command -v swiftc >/dev/null 2>&1; then
  echo "error: swiftc not found. Install Xcode or the Xcode Command Line Tools (xcode-select --install)." >&2
  exit 1
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "Compiling..."
swiftc -O \
  -framework AppKit -framework CoreGraphics -framework IOKit -framework ServiceManagement \
  -o "$APP/Contents/MacOS/$EXEC_NAME" \
  Sources/main.swift

cp Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "Signing (ad-hoc)..."
codesign --force --deep --sign - "$APP"

echo "Built: $APP"

if [[ "${1:-}" == "--install" ]]; then
  DEST="$HOME/Applications/$APP_NAME.app"
  mkdir -p "$HOME/Applications"
  # Quit a running copy so the new one can replace it.
  if pgrep -x "$EXEC_NAME" >/dev/null 2>&1; then
    osascript -e "tell application \"$APP_NAME\" to quit" >/dev/null 2>&1 || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      pgrep -x "$EXEC_NAME" >/dev/null 2>&1 || break
      sleep 0.3
    done
    pkill -x "$EXEC_NAME" >/dev/null 2>&1 || true
  fi
  rm -rf "$DEST"
  cp -R "$APP" "$DEST"
  open "$DEST"
  echo "Installed and launched: $DEST"
elif [[ -n "${1:-}" ]]; then
  echo "Unknown option: $1 (use --install)" >&2
  exit 1
fi
