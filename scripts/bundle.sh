#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="ViraMatn"
APP_BUNDLE="${ROOT_DIR}/build/${APP_NAME}.app"
CONFIG="${1:-release}"

echo "Building ${APP_NAME} (${CONFIG})..."
cd "${ROOT_DIR}"
EXTRA_SWIFT_FLAGS="${SWIFT_BUILD_FLAGS:-}"
if [[ "${BUILD_UNIVERSAL:-0}" == "1" ]] && [[ "${EXTRA_SWIFT_FLAGS}" != *"--arch"* ]]; then
  EXTRA_SWIFT_FLAGS="${EXTRA_SWIFT_FLAGS} --arch arm64 --arch x86_64"
fi

# shellcheck disable=SC2086
if swift build -c "${CONFIG}" ${EXTRA_SWIFT_FLAGS}; then
  # shellcheck disable=SC2086
  BIN_PATH="$(swift build -c "${CONFIG}" ${EXTRA_SWIFT_FLAGS} --show-bin-path)"
  EXECUTABLE="${BIN_PATH}/${APP_NAME}"
else
  echo "swift build failed (likely CLT ManifestAPI mismatch); falling back to direct swiftc build..."
  if [[ "${BUILD_UNIVERSAL:-0}" == "1" ]]; then
    ARCH=arm64 bash "${ROOT_DIR}/scripts/build-direct.sh" "${CONFIG}"
    ARM_BIN="${ROOT_DIR}/.build/direct/${CONFIG}-arm64/${APP_NAME}"
    if ARCH=x86_64 bash "${ROOT_DIR}/scripts/build-direct.sh" "${CONFIG}"; then
      X86_BIN="${ROOT_DIR}/.build/direct/${CONFIG}-x86_64/${APP_NAME}"
      BIN_PATH="${ROOT_DIR}/.build/direct/${CONFIG}-universal"
      mkdir -p "${BIN_PATH}"
      cp -R "${ROOT_DIR}/.build/direct/${CONFIG}-arm64/"*.bundle "${BIN_PATH}/" 2>/dev/null || true
      lipo -create "${ARM_BIN}" "${X86_BIN}" -output "${BIN_PATH}/${APP_NAME}"
      EXECUTABLE="${BIN_PATH}/${APP_NAME}"
      echo "Created universal binary via direct swiftc + lipo."
    else
      echo "Warning: x86_64 direct build failed; continuing with arm64 binary."
      BIN_PATH="${ROOT_DIR}/.build/direct/${CONFIG}-arm64"
      EXECUTABLE="${BIN_PATH}/${APP_NAME}"
    fi
  else
    bash "${ROOT_DIR}/scripts/build-direct.sh" "${CONFIG}"
    BIN_PATH="${ROOT_DIR}/.build/direct/${CONFIG}"
    EXECUTABLE="${BIN_PATH}/${APP_NAME}"
  fi
fi

if [[ ! -f "${EXECUTABLE}" ]]; then
  echo "Error: Built executable not found at ${EXECUTABLE}" >&2
  exit 1
fi

rm -rf "${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources/Fonts"

cp "${EXECUTABLE}" "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
cp "${ROOT_DIR}/ViraMatn/App/Info.plist" "${APP_BUNDLE}/Contents/Info.plist"
cp "${ROOT_DIR}/ViraMatn/Core/Resources/presets.json" "${APP_BUNDLE}/Contents/Resources/presets.json"

ICON_FILE="${ROOT_DIR}/ViraMatn/App/Resources/AppIcon.icns"
if [[ ! -f "${ICON_FILE}" ]]; then
  echo "Generating AppIcon.icns..."
  swift -module-cache-path /tmp/viramatn-swift-cache "${ROOT_DIR}/scripts/generate-icon.swift"
fi
if [[ -f "${ICON_FILE}" ]]; then
  cp "${ICON_FILE}" "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
fi

# Copy SwiftPM resource bundles into Contents/Resources so Bundle.module resolves inside .app
for bundle in "${BIN_PATH}"/*.bundle; do
  if [[ -d "${bundle}" ]]; then
    cp -R "${bundle}" "${APP_BUNDLE}/Contents/Resources/"
  fi
done

# Copy any bundled TTF/OTF fonts
shopt -s nullglob
for font in "${ROOT_DIR}/ViraMatn/App/Resources/Fonts/"*.{ttf,otf}; do
  cp "${font}" "${APP_BUNDLE}/Contents/Resources/Fonts/"
done
shopt -u nullglob

SIGN_ID="${SIGN_IDENTITY:-}"
if [[ -z "${SIGN_ID}" ]] && security find-identity -v -p codesigning 2>/dev/null | grep -q '"ViraMatn Local Dev"'; then
  SIGN_ID="ViraMatn Local Dev"
fi

if [[ -n "${SIGN_ID}" ]]; then
  echo "Signing ${APP_BUNDLE} with identity: ${SIGN_ID}..."
  codesign --force --deep --sign "${SIGN_ID}" "${APP_BUNDLE}"
else
  echo "Signing ${APP_BUNDLE} (ad-hoc)..."
  codesign --force --deep --sign - "${APP_BUNDLE}"
fi
codesign --verify --verbose=2 "${APP_BUNDLE}"

echo "Bundled successfully at: ${APP_BUNDLE}"
if [[ -z "${SIGN_ID}" ]]; then
  echo "Note: Ad-hoc builds get a new cdhash on each rebuild. If Accessibility was enabled for a previous build, run:"
  echo "  tccutil reset Accessibility com.viramatn.app"
  echo "or remove and re-add ViraMatn.app in System Settings -> Privacy & Security -> Accessibility."
fi
