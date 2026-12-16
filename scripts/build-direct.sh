#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="${1:-release}"
TARGET_ARCH="${ARCH:-$(uname -m)}"
if [[ -n "${ARCH:-}" ]]; then
  OUT_DIR="${ROOT_DIR}/.build/direct/${CONFIG}-${TARGET_ARCH}"
else
  OUT_DIR="${ROOT_DIR}/.build/direct/${CONFIG}"
fi
SDK_PATH="$(xcrun --show-sdk-path)"
MODULE_CACHE="/tmp/viramatn-swift-cache"

mkdir -p "${OUT_DIR}" "${MODULE_CACHE}"

OPT_FLAGS=()
CORE_TEST_FLAGS=()
if [[ "${CONFIG}" == "release" ]]; then
  OPT_FLAGS=(-O)
else
  OPT_FLAGS=(-Onone -g)
  CORE_TEST_FLAGS=(-enable-testing)
fi

COMMON_FLAGS=(
  -module-cache-path "${MODULE_CACHE}"
  -swift-version 6
  -target "${TARGET_ARCH}-apple-macosx14.0"
  -sdk "${SDK_PATH}"
  "${OPT_FLAGS[@]}"
)

# Generate SwiftPM-compatible Bundle.module accessor for ViraMatnCore
ACCESSOR_FILE="${OUT_DIR}/resource_bundle_accessor.swift"
cat > "${ACCESSOR_FILE}" <<EOF
import Foundation

private class BundleFinder {}

extension Foundation.Bundle {
    static let module: Bundle = {
        let bundleName = "ViraMatn_ViraMatnCore"
        let candidates = [
            Bundle.main.resourceURL,
            Bundle.main.bundleURL,
            URL(fileURLWithPath: "${OUT_DIR}")
        ]
        for candidate in candidates {
            if let bundlePath = candidate?.appendingPathComponent(bundleName + ".bundle"),
               let bundle = Bundle(url: bundlePath) {
                return bundle
            }
        }
        return Bundle(for: BundleFinder.self)
    }()
}
EOF

# Prepare ViraMatn_ViraMatnCore.bundle with presets.json
CORE_BUNDLE="${OUT_DIR}/ViraMatn_ViraMatnCore.bundle"
rm -rf "${CORE_BUNDLE}"
mkdir -p "${CORE_BUNDLE}/Contents/Resources"
cp "${ROOT_DIR}/ViraMatn/Core/Resources/presets.json" "${CORE_BUNDLE}/Contents/Resources/presets.json"
cp "${ROOT_DIR}/ViraMatn/Core/Resources/presets.json" "${CORE_BUNDLE}/presets.json"
cat > "${CORE_BUNDLE}/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>
    <string>com.viramatn.ViraMatnCore</string>
    <key>CFBundleName</key>
    <string>ViraMatn_ViraMatnCore</string>
    <key>CFBundlePackageType</key>
    <string>BNDL</string>
</dict>
</plist>
EOF

echo "Compiling ViraMatnCore (${CONFIG})..."
swiftc "${COMMON_FLAGS[@]}" ${CORE_TEST_FLAGS[@]+"${CORE_TEST_FLAGS[@]}"} \
  -parse-as-library \
  -emit-library -static \
  -emit-module -emit-module-path "${OUT_DIR}/ViraMatnCore.swiftmodule" \
  -module-name ViraMatnCore \
  -o "${OUT_DIR}/libViraMatnCore.a" \
  "${ROOT_DIR}/ViraMatn/Core/"*.swift "${ACCESSOR_FILE}"

echo "Compiling ViraMatnUI (${CONFIG})..."
swiftc "${COMMON_FLAGS[@]}" \
  -parse-as-library \
  -emit-library -static \
  -emit-module -emit-module-path "${OUT_DIR}/ViraMatnUI.swiftmodule" \
  -module-name ViraMatnUI \
  -I "${OUT_DIR}" \
  -o "${OUT_DIR}/libViraMatnUI.a" \
  "${ROOT_DIR}/ViraMatn/Views/"*.swift

echo "Compiling ViraMatn (${CONFIG})..."
swiftc "${COMMON_FLAGS[@]}" \
  -I "${OUT_DIR}" \
  -L "${OUT_DIR}" \
  -lViraMatnUI \
  -lViraMatnCore \
  -framework AppKit \
  -framework SwiftUI \
  -framework Carbon \
  -framework ApplicationServices \
  -framework Security \
  -framework ServiceManagement \
  -framework CoreText \
  -o "${OUT_DIR}/ViraMatn" \
  "${ROOT_DIR}/ViraMatn/App/"*.swift

echo "Direct build succeeded at ${OUT_DIR}"
