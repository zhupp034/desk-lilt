#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT_DIR/scripts/build-app.sh" release

APP_BUNDLE="$ROOT_DIR/build/DeskLilt.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_BUNDLE/Contents/Info.plist")"
ARCHITECTURES="$(lipo -archs "$APP_BUNDLE/Contents/MacOS/DeskLilt" | tr ' ' '-')"
DIST_DIR="$ROOT_DIR/dist"
STAGE_NAME="DeskLilt-${VERSION}-${ARCHITECTURES}-preview"
STAGE_DIR="$DIST_DIR/$STAGE_NAME"
ZIP_PATH="$DIST_DIR/${STAGE_NAME}.zip"
CHECKSUM_PATH="${ZIP_PATH}.sha256"

rm -rf "$STAGE_DIR" "$ZIP_PATH" "$CHECKSUM_PATH"
mkdir -p "$STAGE_DIR"
ditto "$APP_BUNDLE" "$STAGE_DIR/DeskLilt.app"
cp "$ROOT_DIR/docs/INTERNAL_PREVIEW.md" "$STAGE_DIR/内部预览说明.md"
ditto -c -k --keepParent "$STAGE_DIR" "$ZIP_PATH"
(
  cd "$DIST_DIR"
  shasum -a 256 "$(basename "$ZIP_PATH")" > "$(basename "$CHECKSUM_PATH")"
)
printf 'Preview package: %s\n' "$ZIP_PATH"
printf 'SHA-256: %s\n' "$CHECKSUM_PATH"
