#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -s) == Darwin ]] || { echo 'Packaging must run on macOS.' >&2; exit 1; }
test -d dist/Brewlane.app
root=$PWD
rm -f dist/Brewlane-Universal.zip dist/Brewlane-Universal.dmg dist/SHA256SUMS.txt
work=$(mktemp -d)
mount_dir="$work/mount"
mounted=0
detach_image() {
  local attempt
  for attempt in 1 2 3 4 5; do
    if hdiutil detach "$mount_dir"; then
      mounted=0
      return 0
    fi
    sleep 2
  done
  return 1
}
cleanup() {
  if [[ $mounted == 1 ]]; then
    if ! hdiutil detach "$mount_dir" && ! hdiutil detach "$mount_dir" -force; then
      echo "Unable to detach $mount_dir; leaving temporary files intact." >&2
      return
    fi
  fi
  rm -rf "$work"
}
trap cleanup EXIT
mkdir -p "$work/stage" "$mount_dir"
# Build-only dependencies in an isolated environment; no app/runtime dependencies.
python3 -m venv "$work/venv"
py="$work/venv/bin/python"
"$py" -m pip install --disable-pip-version-check --require-hashes --only-binary=:all: -r scripts/dmg-requirements.txt
# Preserve the app bundle and existing ad-hoc signature.
ditto dist/Brewlane.app "$work/stage/Brewlane.app"
ln -s /Applications "$work/stage/Applications"
# Render the full branded installer background at both resolutions on macOS.
swift scripts/background.swift "$work/backgrounds"
"$py" scripts/layout.py check-assets "$work/backgrounds"
tiffutil -cathidpicheck "$work/backgrounds/background.png" "$work/backgrounds/background@2x.png" -out "$work/stage/.background.tiff"
hdiutil create -volname Brewlane -fs HFS+ -srcfolder "$work/stage" -format UDRW -ov "$work/writable.dmg"
hdiutil attach "$work/writable.dmg" -nobrowse -noautoopen -owners off -mountpoint "$mount_dir"
mounted=1
# Keep Finder metadata outside the signed application bundle.
# SetFile -a E adds com.apple.FinderInfo and breaks strict signature verification.
"$py" scripts/layout.py write "$mount_dir"
# Fail before compression if staging or layout generation modified the signed app.
codesign --verify --strict --verbose=2 "$mount_dir/Brewlane.app"
# Do not use bless --openfolder: unsupported on current Apple Silicon/macOS.
sync
detach_image
hdiutil convert "$work/writable.dmg" -format UDZO -ov -o "$work/Brewlane-Universal.dmg"
hdiutil verify "$work/Brewlane-Universal.dmg"
# Re-mount at a different path to check the background alias travels with the image.
mount_dir="$work/final-mount"
mkdir -p "$mount_dir"
hdiutil attach "$work/Brewlane-Universal.dmg" -readonly -nobrowse -noautoopen -owners off -mountpoint "$mount_dir"
mounted=1
"$py" scripts/layout.py verify "$mount_dir"
cmp "$work/stage/.background.tiff" "$mount_dir/.background.tiff"
codesign --verify --strict --verbose=2 "$mount_dir/Brewlane.app"
lipo "$mount_dir/Brewlane.app/Contents/MacOS/Brewlane" -verify_arch arm64 x86_64
detach_image
mv "$work/Brewlane-Universal.dmg" "$root/dist/Brewlane-Universal.dmg"
shasum -a 256 dist/Brewlane-Universal.dmg
