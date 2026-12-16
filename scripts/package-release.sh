#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT_DIR}"

echo "Verifying shared sync and version consistency..."
node scripts/sync-shared.mjs --check
node scripts/bump-version.mjs --check

VERSION="$(plutil -extract CFBundleShortVersionString raw -o - "${ROOT_DIR}/ViraMatn/App/Info.plist")"
DIST_DIR="${ROOT_DIR}/dist"
APP_BUNDLE="${ROOT_DIR}/build/ViraMatn.app"

FONTS_DIR="${ROOT_DIR}/ViraMatn/App/Resources/Fonts"
if ! compgen -G "${FONTS_DIR}/*.ttf" > /dev/null && ! compgen -G "${FONTS_DIR}/*.otf" > /dev/null; then
  echo "Bundled Vazirmatn fonts not found; fetching..."
  bash "${ROOT_DIR}/scripts/fetch-fonts.sh"
fi

echo "Building release macOS app bundle (v${VERSION})..."
bash "${ROOT_DIR}/scripts/bundle.sh" release

if [[ ! -d "${APP_BUNDLE}" ]]; then
  echo "Error: App bundle not found at ${APP_BUNDLE}" >&2
  exit 1
fi

echo "Building Chrome/Edge/Brave extension..."
node scripts/build-extension.mjs

rm -rf "${DIST_DIR}"
mkdir -p "${DIST_DIR}"

MAC_ZIP="${DIST_DIR}/ViraMatn-${VERSION}-macOS.zip"
MAC_DMG="${DIST_DIR}/ViraMatn-${VERSION}-macOS.dmg"
EXT_ZIP="${DIST_DIR}/ViraMatn-Extension-${VERSION}.zip"
CHECKSUMS="${DIST_DIR}/SHA256SUMS.txt"

echo "Creating ${MAC_ZIP}..."
ditto -c -k --sequesterRsrc --keepParent "${APP_BUNDLE}" "${MAC_ZIP}"

echo "Creating ${MAC_DMG}..."
DMG_STAGING="$(mktemp -d)"
cleanup() {
  rm -rf "${DMG_STAGING}"
}
trap cleanup EXIT

cp -R "${APP_BUNDLE}" "${DMG_STAGING}/ViraMatn.app"
ln -s /Applications "${DMG_STAGING}/Applications"

if [[ -f "${ROOT_DIR}/ViraMatn/App/Resources/AppIcon.icns" ]]; then
  cp "${ROOT_DIR}/ViraMatn/App/Resources/AppIcon.icns" "${DMG_STAGING}/.VolumeIcon.icns"
fi

hdiutil create \
  -volname "ViraMatn ${VERSION}" \
  -srcfolder "${DMG_STAGING}" \
  -ov \
  -format UDZO \
  "${MAC_DMG}"

hdiutil verify "${MAC_DMG}"

echo "Creating ${EXT_ZIP}..."
(
  cd "${ROOT_DIR}/extension/dist"
  zip -qr "${EXT_ZIP}" .
)

echo "Generating SHA256SUMS.txt..."
(
  cd "${DIST_DIR}"
  shasum -a 256 ViraMatn-* > "${CHECKSUMS}"
)

echo ""
echo "Release artifacts ready in ${DIST_DIR}:"
ls -lh "${DIST_DIR}"
echo ""
cat "${CHECKSUMS}"
