#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d "${TMPDIR:-/tmp}/veyl-build.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
xcodebuild -project Veyl.xcodeproj -scheme Veyl \
    -configuration Release \
    -destination generic/platform=macOS -derivedDataPath "$work" \
    DEPLOYMENT_POSTPROCESSING=YES STRIP_INSTALLED_PRODUCT=YES STRIP_STYLE=all \
    ONLY_ACTIVE_ARCH=NO ARCHS="arm64 x86_64" \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="${DEVELOPER_ID:--}" "$@" build
product="$work"/Build/Products/Release/Veyl.app
codesign --verify --strict --deep "$product"
python3 Tools/VerifyPaths.py "$product"
for arch in arm64 x86_64; do lipo -archs "$product/Contents/MacOS/Veyl" | grep -qw "$arch"; done
destination=build/Build/Products/Release
mkdir -p "$destination"
if [[ -d "$destination/Veyl.app" ]]; then
    mv "$destination/Veyl.app" "$work/previous.app"
fi
if ! mv "$product" "$destination/Veyl.app"; then
    if [[ -d "$work/previous.app" ]]; then mv "$work/previous.app" "$destination/Veyl.app"; fi
    exit 1
fi
