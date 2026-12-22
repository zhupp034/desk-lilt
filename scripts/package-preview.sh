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
DMG_PATH="$DIST_DIR/${STAGE_NAME}.dmg"
CHECKSUM_PATH="${DMG_PATH}.sha256"

rm -rf "$STAGE_DIR" "$DMG_PATH" "$CHECKSUM_PATH" \
  "$DIST_DIR/${STAGE_NAME}.zip" "$DIST_DIR/${STAGE_NAME}.zip.sha256"
mkdir -p "$STAGE_DIR"
ditto "$APP_BUNDLE" "$STAGE_DIR/DeskLilt.app"
cp "$ROOT_DIR/docs/INTERNAL_PREVIEW.md" "$STAGE_DIR/内部预览说明.md"
ln -s /Applications "$STAGE_DIR/Applications"

hdiutil create \
  -volname "DeskLilt ${VERSION} Preview" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDZO \
  -fs HFS+ \
  "$DMG_PATH" >/dev/null
hdiutil verify "$DMG_PATH" >/dev/null
(
  cd "$DIST_DIR"
  shasum -a 256 "$(basename "$DMG_PATH")" > "$(basename "$CHECKSUM_PATH")"
)
printf 'Preview package: %s\n' "$DMG_PATH"
printf 'SHA-256: %s\n' "$CHECKSUM_PATH"
