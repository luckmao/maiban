#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=2.1.7
out="$PWD/artifacts/$version"
mkdir -p build "$out"
stage=$(mktemp -d "$PWD/build/package.XXXXXX")
trap 'rm -rf "$stage"' EXIT
payload="$stage/payload"
app="$payload/Applications/Charge80.app"
support="$payload/Library/Application Support/Charge80"
mkdir -p "$app/Contents/"{MacOS,Resources}
swift build -c release -Xswiftc -debug-prefix-map -Xswiftc "$PWD=." -Xswiftc -file-prefix-map -Xswiftc "$PWD=." 2>&1 | tee "$out/swift-build.log"
cp .build/release/Charge80 "$app/Contents/MacOS/"
# Drop linker debug references to absolute paths before signing the app.
strip -S "$app/Contents/MacOS/Charge80"
cp README.md LICENSE THIRD_PARTY.md "$app/Contents/Resources/"
cat Sources/Charge80/Assistant/MaiMark.swift scripts/icon.swift > "$stage/icon.swift"
swift "$stage/icon.swift" "$stage/Charge80.iconset" "$out"
iconutil -c icns "$stage/Charge80.iconset" -o "$app/Contents/Resources/Charge80.icns"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.charge80.app</string>
<key>CFBundleName</key><string>麦伴</string>
<key>CFBundleDisplayName</key><string>Charge80</string>
<key>CFBundleExecutable</key><string>Charge80</string>
<key>CFBundleIconFile</key><string>Charge80.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>16</string>
<key>CFBundleDevelopmentRegion</key><string>zh-Hans</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
# Finder matches the unlocalized display name to the installed filename.
# Keep the existing path, bundle identity, login item and support tools intact.
localize_name() {
    local dest="$1/Contents/Resources/zh-Hans.lproj"
    mkdir -p "$dest"
    printf '"CFBundleDisplayName" = "%s";\n"CFBundleName" = "%s";\n' "$2" "$2" > "$dest/InfoPlist.strings"
    plutil -lint "$dest/InfoPlist.strings"
}
localize_name "$app" 麦伴
codesign --force --sign - "$app"
codesign --verify --strict "$app"

# A separate identifier lets Finder open the new panel alongside the installed copy.
preview="$out/麦伴预览.app"
ditto "$app" "$preview"
plutil -replace CFBundleIdentifier -string local.charge80.preview "$preview/Contents/Info.plist"
plutil -replace CFBundleName -string '麦伴预览' "$preview/Contents/Info.plist"
plutil -replace CFBundleDisplayName -string 麦伴预览 "$preview/Contents/Info.plist"
localize_name "$preview" 麦伴预览
codesign --force --sign - "$preview"
codesign --verify --strict "$preview"

pkgbuild --analyze --root "$payload" "$stage/components.plist"
/usr/libexec/PlistBuddy -c 'Set :0:BundleIsRelocatable false' "$stage/components.plist"
# This upgrade intentionally has no scripts and no files outside /Applications.
pkgbuild --root "$payload" --component-plist "$stage/components.plist" \
    --identifier local.charge80.ui --version "$version" --install-location / \
    --ownership recommended "$out/MaiBan-$version-UI.pkg"
if [[ "$#" == 1 && "$1" == "--ui-only" ]]; then exit 0; fi

mkdir -p "$support" "$stage/scripts"
# Match the app deployment target. powerkit-go pins a higher target for three IOKit objects.
export MACOSX_DEPLOYMENT_TARGET=14.0
export CGO_CFLAGS="$(go env CGO_CFLAGS) -mmacosx-version-min=14.0"
export CGO_LDFLAGS="$(go env CGO_LDFLAGS) -mmacosx-version-min=14.0"
(cd vendor/batt && go build -buildvcs=false -trimpath -o "$support/batt" ./cmd/batt &&
    go build -buildvcs=false -trimpath -o "$support/charge80-hardware" ./cmd/charge80-hardware) 2>&1 | tee "$out/go-build.log"
codesign --force --sign - "$support/batt"
codesign --force --sign - "$support/charge80-hardware"
bash scripts/go-licenses.sh > "$support/THIRD_PARTY_LICENSES.txt"
cp scripts/uninstall.sh "$support/"
cp scripts/preinstall scripts/postinstall "$stage/scripts/"
chmod 755 "$stage/scripts/"* "$support/uninstall.sh"
pkgbuild --root "$payload" --component-plist "$stage/components.plist" --scripts "$stage/scripts" \
    --identifier local.charge80.package --version "$version" --install-location / \
    --ownership recommended "$out/MaiBan-$version.pkg"
# Include the exact source used for this build, with no local status or diagnosis files.
COPYFILE_DISABLE=1 tar -czf "$out/MaiBan-$version-source.tar.gz" --exclude='.git' --exclude='.DS_Store' --exclude='._*' --exclude='__MACOSX' \
    Package.swift Sources Tests scripts vendor/batt docs README.md THIRD_PARTY.md LICENSE .gitignore
(cd "$out" && shasum -a 256 "MaiBan-$version.pkg" "MaiBan-$version-UI.pkg" "MaiBan-$version-source.tar.gz" > SHA256SUMS)
