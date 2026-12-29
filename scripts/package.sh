#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
stage="$work/stage"
mount="$work/mount"
mounted=0
cleanup() {
  if (( mounted )); then
    hdiutil detach "$mount" -quiet || hdiutil detach "$mount" -force -quiet || return
  fi
  rm -rf "$work"
}
trap cleanup EXIT
mkdir -p "$stage" "$mount"
ditto dist/Brewlane.app "$stage/Brewlane.app"
ln -s /Applications "$stage/Applications"
python3 -m venv "$work/venv"
py="$work/venv/bin/python"
"$py" -m pip install --disable-pip-version-check --require-hashes --only-binary=:all: -r scripts/dmg-requirements.txt
swift scripts/background.swift "$work"
tiffutil -cathidpicheck "$work/background-1.png" "$work/background-2.png" -out "$stage/.background.tiff"
hdiutil create -quiet -volname Brewlane -fs HFS+ -srcfolder "$stage" -format UDRW -ov "$work/writable.dmg"
hdiutil attach -quiet -nobrowse -noautoopen -owners off -mountpoint "$mount" "$work/writable.dmg"
mounted=1
"$py" scripts/layout.py write "$mount"
codesign --verify --strict --verbose=2 "$mount/Brewlane.app"
sync
hdiutil detach "$mount"
mounted=0
hdiutil convert "$work/writable.dmg" -format UDZO -ov -o dist/Brewlane-Universal.dmg
hdiutil verify dist/Brewlane-Universal.dmg
mkdir -p "$mount"
hdiutil attach -quiet -readonly -nobrowse -noautoopen -owners off -mountpoint "$mount" dist/Brewlane-Universal.dmg
mounted=1
"$py" scripts/layout.py verify "$mount"
codesign --verify --strict --verbose=2 "$mount/Brewlane.app"
lipo "$mount/Brewlane.app/Contents/MacOS/Brewlane" -verify_arch arm64 x86_64
