#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bash "${ROOT_DIR}/scripts/build-direct.sh" debug

OUT_DIR="${ROOT_DIR}/.build/direct/debug"
SDK_PATH="$(xcrun --show-sdk-path)"
MODULE_CACHE="/tmp/viramatn-swift-cache"
TEST_FRAMEWORKS="/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
TEST_PLUGINS="/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"

RUNNER_FILE="${OUT_DIR}/DirectTestRunner.swift"
cat > "${RUNNER_FILE}" <<'EOF'
import Testing

@main
struct DirectTestRunner {
    static func main() async {
        await Testing.__swiftPMEntryPoint() as Never
    }
}
EOF

echo "Compiling ViraMatnTests..."
swiftc \
  -module-cache-path "${MODULE_CACHE}" \
  -swift-version 6 \
  -target arm64-apple-macosx14.0 \
  -sdk "${SDK_PATH}" \
  -Onone -g \
  -I "${OUT_DIR}" \
  -L "${OUT_DIR}" \
  -lViraMatnCore \
  -F "${TEST_FRAMEWORKS}" \
  -plugin-path "${TEST_PLUGINS}" \
  -Xlinker -rpath -Xlinker "${TEST_FRAMEWORKS}" \
  -Xlinker -rpath -Xlinker "/Library/Developer/CommandLineTools/Library/Developer/usr/lib" \
  -framework Testing \
  -framework Foundation \
  -o "${OUT_DIR}/ViraMatnTestsRunner" \
  "${ROOT_DIR}/ViraMatn/Tests/"*.swift "${RUNNER_FILE}"

echo "Running ViraMatnTests..."
"${OUT_DIR}/ViraMatnTestsRunner" --testing-library swift-testing
