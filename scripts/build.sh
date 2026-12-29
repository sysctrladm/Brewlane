#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(cat VERSION)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
(( 10#${version##*.} % 2 == 0 ))
export MACOSX_DEPLOYMENT_TARGET=14.0
rm -rf dist
mkdir -p dist/Brewlane.app/Contents/{MacOS,Resources}
app=dist/Brewlane.app
for arch in arm64 x86_64; do
  swift build -c release --arch "$arch" --product Brewlane
  path=$(swift build -c release --arch "$arch" --show-bin-path)
  cp "$path/Brewlane" "dist/Brewlane-$arch"
done
lipo -create dist/Brewlane-arm64 dist/Brewlane-x86_64 -output "$app/Contents/MacOS/Brewlane"
lipo -verify_arch arm64 x86_64 "$app/Contents/MacOS/Brewlane"
swift scripts/icons.swift dist
iconutil -c icns dist/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
cp dist/Icon{Light,Dark}.png "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>ir.rootprompt.brewlane</string>
<key>CFBundleName</key><string>Brewlane</string>
<key>CFBundleDisplayName</key><string>Brewlane</string>
<key>CFBundleExecutable</key><string>Brewlane</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
<key>NSHumanReadableCopyright</key><string>© 2026 RootPrompt</string>
</dict></plist>
PLIST
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict --verbose=2 "$app"
