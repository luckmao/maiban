#!/bin/bash
# Inspect the local build without running Installer or interacting with launchd.
set -euo pipefail
cd "$(dirname "$0")/.."
out="$PWD/artifacts/2.1.7"
cd "$out"
shasum -a 256 -c SHA256SUMS
tar -tzf MaiBan-2.1.7-source.tar.gz > source-files.txt
if grep -E '(^|/)(\.git|\.DS_Store|__MACOSX|\.env|\._[^/]*)(/|$)|^(build|output|artifacts)/' source-files.txt; then exit 1; fi
grep -qx 'vendor/batt/cmd/charge80-hardware/main.go' source-files.txt
grep -qx 'vendor/batt/LICENSE' source-files.txt
stage=$(mktemp -d "$TMPDIR/charge80-check.XXXXXX")
trap 'rm -rf "$stage"' EXIT
pkgutil --expand-full MaiBan-2.1.7-UI.pkg "$stage/ui"
pkgutil --expand-full MaiBan-2.1.7.pkg "$stage/full"
test ! -e "$stage/ui/Scripts"
if grep -q '<scripts' "$stage/ui/PackageInfo"; then exit 1; fi
if find "$stage/ui/Payload" -mindepth 1 | grep -Ev '/Payload/Applications(/Charge80\.app(/.*)?)?$'; then exit 1; fi
for variant in ui full; do
  root="$stage/$variant"
  grep -q 'relocatable="false"' "$root/PackageInfo"
  app="$root/Payload/Applications/Charge80.app"
  test "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" = 2.1.7
  test "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" = local.charge80.app
  test "$(plutil -extract CFBundleName raw "$app/Contents/Info.plist")" = 麦伴
  grep -q '"CFBundleDisplayName" = "麦伴"' "$app/Contents/Resources/zh-Hans.lproj/InfoPlist.strings"
  codesign --verify --strict "$app"
done
diff -qr "$stage/ui/Payload/Applications" "$stage/full/Payload/Applications"
codesign --verify --strict "麦伴预览.app"
test "$(plutil -extract CFBundleIdentifier raw "麦伴预览.app/Contents/Info.plist")" = local.charge80.preview
support="$stage/full/Payload/Library/Application Support/Charge80"
test ! -e "$support/config.json"
test -s "$support/THIRD_PARTY_LICENSES.txt"
codesign --verify --strict "$support/batt"
codesign --verify --strict "$support/charge80-hardware"
for binary in "$app/Contents/MacOS/Charge80" "$support/batt" "$support/charge80-hardware"; do
  if LC_ALL=C grep -aEq '/Users/[^/]+/|/private/var/folders/' "$binary"; then
    echo "Local build path detected in $(basename "$binary")" >&2
    exit 1
  fi
done
for file in "$support/uninstall.sh" "$stage/full/Scripts/"{preinstall,postinstall}; do
  test -x "$file"
  bash -n "$file"
done
echo "App signatures, preview identity, script-free UI package and full package contents verified."
