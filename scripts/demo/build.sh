#!/usr/bin/env bash
# Builds the demo copy of ViraMatn and the recorder into build/demo/.
# The demo copy has its own ID, so it never touches your ViraMatn settings or history.
# Usage: bash scripts/demo/build.sh [app|recorder]   (default: both)
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="${ROOT}/build/demo"
PART="${1:-all}"
mkdir -p "${OUT}"

if [[ "${PART}" != "recorder" ]]; then
  bash "${ROOT}/scripts/build-direct.sh" release
  BIN="${ROOT}/.build/direct/release"
  APP="${OUT}/ViraMatn Demo.app"
  rm -rf "${APP}"
  mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources/Fonts"
  cp "${BIN}/ViraMatn" "${APP}/Contents/MacOS/"
  cp "${ROOT}/ViraMatn/App/Info.plist" "${APP}/Contents/"
  cp "${ROOT}/ViraMatn/Core/Resources/presets.json" "${ROOT}/ViraMatn/App/Resources/AppIcon.icns" "${APP}/Contents/Resources/"
  cp -R "${BIN}"/*.bundle "${APP}/Contents/Resources/"
  cp "${ROOT}"/ViraMatn/App/Resources/Fonts/*.ttf "${APP}/Contents/Resources/Fonts/" 2>/dev/null || true
  plutil -replace CFBundleIdentifier -string com.viramatn.demo "${APP}/Contents/Info.plist"
  plutil -replace CFBundleDisplayName -string "ViraMatn Demo" "${APP}/Contents/Info.plist"
  plutil -replace CFBundleName -string "ViraMatn Demo" "${APP}/Contents/Info.plist"
  codesign --force --deep --sign - "${APP}"

  # The demo profile: Persian, a local prepared answer, and AI only when a tone is picked.
  D=com.viramatn.demo
  defaults delete "${D}" 2>/dev/null || true
  defaults write "${D}" viramatn.appLanguage fa
  defaults write "${D}" viramatn.hasCompletedOnboarding -bool true
  defaults write "${D}" viramatn.selectedProvider ollama
  defaults write "${D}" viramatn.ollamaBaseURL "http://127.0.0.1:11499/v1"
  defaults write "${D}" viramatn.modelOverrides -data "$(printf '{"ollama":"demo"}' | xxd -p)"
  defaults write "${D}" viramatn.defaultTone friendly
  defaults write "${D}" viramatn.manualAIOnly -bool true
  defaults write "${D}" viramatn.showInDock -bool false
  defaults write "${D}" viramatn.automaticallyCheckForUpdates -bool false
fi

if [[ "${PART}" != "app" ]]; then
  # macOS ties permissions to this exact build, so rebuild it only when Recorder.swift changes.
  REC="${OUT}/ViraMatn Recorder.app"
  rm -rf "${REC}"
  mkdir -p "${REC}/Contents/MacOS"
  swiftc -O -swift-version 6 -target "$(uname -m)-apple-macosx14.0" \
    -o "${REC}/Contents/MacOS/Recorder" "${ROOT}/scripts/demo/Recorder.swift"
  plutil -create xml1 "${REC}/Contents/Info.plist"
  for pair in CFBundleIdentifier=com.viramatn.demo.recorder CFBundleName="ViraMatn Recorder" \
    CFBundleExecutable=Recorder CFBundlePackageType=APPL CFBundleShortVersionString=1.0 LSMinimumSystemVersion=14.0; do
    plutil -insert "${pair%%=*}" -string "${pair#*=}" "${REC}/Contents/Info.plist"
  done
  plutil -insert LSUIElement -bool true "${REC}/Contents/Info.plist"
  codesign --force --sign - "${REC}"
fi
echo "Ready in ${OUT}"
