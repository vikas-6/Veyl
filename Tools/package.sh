#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=build/Build/Products/Release/Veyl.app
work=$(mktemp -d "$PWD/build/stage.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p dist
swiftc -module-cache-path "$work/cache" Tools/Installer.swift -o "$work/art"
for cpu in arm64 x86_64; do
    name=Apple-Silicon
    [[ $cpu == arm64 ]] || name=Intel
    stage="$work/$cpu"
    mkdir -p "$stage/.background"
    "$work/art" "${name//-/ }" "$work"
    cp "$work/background.png" "$stage/.background/background.png"
    ditto --arch "$cpu" "$app" "$stage/Veyl.app"
    thin="$stage/Veyl.app"
    [[ "$(lipo -archs "$thin/Contents/MacOS/Veyl")" == "$cpu" ]]
    if [[ -n "${DEVELOPER_ID:-}" ]]; then
        : "${NOTARY_PROFILE:?Set your notary profile}"
        codesign -f -s "$DEVELOPER_ID" --options runtime --timestamp "$thin"
        ditto -c -k --keepParent "$thin" "$work/$cpu.zip"
        xcrun notarytool submit "$work/$cpu.zip" --keychain-profile "$NOTARY_PROFILE" --wait
        xcrun stapler staple "$thin"
        spctl --assess --type execute "$thin"
    else
        codesign -f -s - --options runtime "$thin"
    fi
    codesign --verify --strict --deep "$thin"
    python3 Tools/VerifyPaths.py "$thin"
    ln -s /Applications "$stage/Applications"
    cp "$thin/Contents/Resources/VeylMark.icns" "$stage/.VolumeIcon.icns"
    SetFile -a C "$stage"
    python3 Tools/FinderLayout.py "$stage/.DS_Store"
    hdiutil makehybrid -hfs -hfs-volume-name Veyl -hfs-openfolder "$stage" -o "$work/$cpu-raw.dmg" "$stage"
    raw="$work/$cpu-raw.dmg"
    [[ -f "$raw" ]] || raw="$raw.iso"
    python3 Tools/FinderLayout.py "$raw"
    dmg="$work/Veyl-$name.dmg"
    hdiutil convert "$raw" -format UDZO -o "$dmg"
    if [[ -n "${DEVELOPER_ID:-}" ]]; then
        codesign -s "$DEVELOPER_ID" --timestamp "$dmg"
        xcrun notarytool submit "$dmg" --keychain-profile "$NOTARY_PROFILE" --wait
        xcrun stapler staple "$dmg"
        xcrun stapler validate "$dmg"
    fi
    hdiutil verify "$dmg"
    mv "$dmg" dist/
done
(cd dist && shasum -a 256 Veyl-Apple-Silicon.dmg Veyl-Intel.dmg > SHA256SUMS.txt)
