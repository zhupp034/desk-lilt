#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="DeskLilt"
DISPLAY_NAME="DeskLilt"
BUNDLE_ID="io.github.zhupp034.mac-scroll-helper"
VERSION="0.2.0"
BUILD_NUMBER="3"
SIGN_IDENTITY="${DESKELILT_SIGN_IDENTITY:-DeskLilt Local Signing}"
SIGN_KEYCHAIN="${DESKELILT_SIGN_KEYCHAIN:-$HOME/Library/Keychains/login.keychain-db}"
BUILD_CONFIG="${1:-release}"

if [[ "$BUILD_CONFIG" != "debug" && "$BUILD_CONFIG" != "release" ]]; then
  echo "Usage: $0 [debug|release]" >&2
  exit 1
fi

echo "==> Building ${APP_NAME} (${BUILD_CONFIG})..."
swift build --package-path "$ROOT_DIR" -c "$BUILD_CONFIG"

BIN_DIR="$(swift build --package-path "$ROOT_DIR" -c "$BUILD_CONFIG" --show-bin-path)"
BIN_PATH="${BIN_DIR}/${APP_NAME}"
if [[ ! -x "$BIN_PATH" ]]; then
  echo "Error: executable not found at ${BIN_PATH}" >&2
  exit 1
fi

OUT_DIR="${ROOT_DIR}/build"
APP_BUNDLE="${OUT_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "${MACOS_DIR}/${APP_NAME}"
chmod +x "${MACOS_DIR}/${APP_NAME}"

if [[ -f "${ROOT_DIR}/Resources/DeskLilt.png" ]]; then
  cp "${ROOT_DIR}/Resources/DeskLilt.png" "${RESOURCES_DIR}/DeskLiltMenuIcon.png"
fi

ICON_KEY=""
if command -v iconutil >/dev/null 2>&1 && [[ -f "${ROOT_DIR}/scripts/generate-icon.swift" ]]; then
  echo "==> Generating AppIcon.icns..."
  TMP_ICON_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_ICON_DIR"' EXIT
  ICONSET_DIR="${TMP_ICON_DIR}/AppIcon.iconset"
  swift "${ROOT_DIR}/scripts/generate-icon.swift" "$ICONSET_DIR"
  iconutil -c icns "$ICONSET_DIR" -o "${RESOURCES_DIR}/AppIcon.icns"
  ICON_KEY=$'  <key>CFBundleIconFile</key>\n  <string>AppIcon</string>'
fi

cat > "${CONTENTS_DIR}/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>zh_CN</string>
  <key>CFBundleDisplayName</key>
  <string>${DISPLAY_NAME}</string>
  <key>CFBundleExecutable</key>
  <string>${APP_NAME}</string>
${ICON_KEY}
  <key>CFBundleIdentifier</key>
  <string>${BUNDLE_ID}</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>${APP_NAME}</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundleVersion</key>
  <string>${BUILD_NUMBER}</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
EOF

IDENTITIES="$(security find-identity -p codesigning "$SIGN_KEYCHAIN" 2>/dev/null || true)"
if [[ -n "$SIGN_IDENTITY" && "$IDENTITIES" == *"\"$SIGN_IDENTITY\""* ]]; then
  echo "==> Signing ${APP_BUNDLE} with ${SIGN_IDENTITY}..."
  codesign --force --deep --sign "$SIGN_IDENTITY" --keychain "$SIGN_KEYCHAIN" \
    --identifier "$BUNDLE_ID" "$APP_BUNDLE"
else
  echo "Warning: signing identity '${SIGN_IDENTITY}' was not found in ${SIGN_KEYCHAIN}; falling back to ad-hoc signing." >&2
  echo "         TCC permissions will need reauthorization after each rebuild." >&2
  codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$APP_BUNDLE"
fi
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"

echo "==> Done: ${APP_BUNDLE}"
