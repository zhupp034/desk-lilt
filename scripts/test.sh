#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CLT_FRAMEWORKS="/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
CLT_USR_LIB="/Library/Developer/CommandLineTools/Library/Developer/usr/lib"

if [[ -d "${CLT_FRAMEWORKS}/Testing.framework" ]]; then
  exec swift test --package-path "$ROOT_DIR" \
    --disable-xctest --enable-swift-testing \
    -Xswiftc -F -Xswiftc "$CLT_FRAMEWORKS" \
    -Xlinker -F -Xlinker "$CLT_FRAMEWORKS" \
    -Xlinker -rpath -Xlinker "$CLT_FRAMEWORKS" \
    -Xlinker -rpath -Xlinker "$CLT_USR_LIB"
else
  exec swift test --package-path "$ROOT_DIR"
fi
