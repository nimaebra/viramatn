#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FONTS_DIR="${ROOT_DIR}/ViraMatn/App/Resources/Fonts"
TMP_DIR="$(mktemp -d)"

cleanup() {
  rm -rf "${TMP_DIR}"
}
trap cleanup EXIT

VERSION="v33.003"
ARCHIVE_URL="https://github.com/rastikerdar/vazirmatn/releases/download/${VERSION}/vazirmatn-${VERSION}.zip"

echo "Downloading Vazirmatn ${VERSION} (SIL OFL 1.1)..."
curl -fL "${ARCHIVE_URL}" -o "${TMP_DIR}/vazirmatn.zip"
unzip -q "${TMP_DIR}/vazirmatn.zip" -d "${TMP_DIR}/extracted"

mkdir -p "${FONTS_DIR}"
for weight in Regular Medium SemiBold Bold; do
  SRC="$(find "${TMP_DIR}/extracted" -name "Vazirmatn-${weight}.ttf" | head -n 1)"
  if [[ -n "${SRC}" ]]; then
    cp "${SRC}" "${FONTS_DIR}/"
    echo "Installed $(basename "${SRC}")"
  fi
done

echo "Done. Fonts placed in ${FONTS_DIR}"
