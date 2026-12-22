# Releasing Veyl

The source, documentation and release tags live in `vikas-6/Veyl`. Keep installers in GitHub Releases.

1. Update the marketing version and increment the build number in `App.xcconfig`. Run `./build.sh` and `./test.sh`.
2. For local installer tests, run `./Tools/package.sh` after building. Local builds use ad-hoc signatures by default. Do not describe these as notarized.
3. For distribution, set `DEVELOPER_ID` to your Developer ID Application identity and `NOTARY_PROFILE` to your existing notarytool Keychain profile. Run `./release.sh` with both variables exported. Check stapling and Gatekeeper on the finished downloads.
4. Run `(cd dist && shasum -a 256 -c SHA256SUMS.txt)`. Test installation, launch, notifications guidance and app switching on both Intel and Apple Silicon Macs.
5. Push the tested commit. Create a release tagged with the marketing version, such as `v1.4.0`. Attach exactly `Veyl-Apple-Silicon.dmg`, `Veyl-Intel.dmg` and `SHA256SUMS.txt` from `dist/`. Use a pre-release for ad-hoc builds. Update the versioned README download links and verify every asset.

To verify a single download, run `shasum -a 256 Veyl-Intel.dmg` or `shasum -a 256 Veyl-Apple-Silicon.dmg` and compare the result with the matching line in the published checksum file.
