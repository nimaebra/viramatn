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
# SHA-256 of each font in this release. They match the hashes jsDelivr publishes for vazirmatn@33.0.3.
# Update them together with VERSION.
while read -r weight expected; do
  SRC="$(find "${TMP_DIR}/extracted" -name "Vazirmatn-${weight}.ttf" | head -n 1)"
  if [[ -z "${SRC}" ]]; then
    echo "Vazirmatn-${weight}.ttf is missing from the archive." >&2
    exit 1
  fi
  actual="$(shasum -a 256 "${SRC}" | cut -d ' ' -f 1)"
  if [[ "${actual}" != "${expected}" ]]; then
    echo "Vazirmatn-${weight}.ttf does not match its checksum (got ${actual})." >&2
    exit 1
  fi
  cp "${SRC}" "${FONTS_DIR}/"
  echo "Installed Vazirmatn-${weight}.ttf"
done <<'FONTS'
Regular b69fd4c680b8f3f225feabcc655a2c585d97627b8f5f5c0f9985e894069f3a56
Medium b986623e4ddef10755e04be39f8ea7bcb1dc08bfe8dd0aa6af395736f256ad4a
SemiBold 3f239d8364c14ee32c46b6839fa197c28958358b82a9673d2c6acc8506d78bc5
Bold f635fdbea28f265de395ba83b4b1570dcf2f58d13c65469e61903b1c2d2ae723
FONTS

echo "Done. Fonts placed in ${FONTS_DIR}"
