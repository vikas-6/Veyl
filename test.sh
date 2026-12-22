#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d "${TMPDIR:-/tmp}/veyl-tests.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
swiftc -module-cache-path "$work/cache" Sources/Protection/Policy.swift Tests/main.swift -o "$work/policy"
"$work/policy"
cp Tests/Interface.swift "$work/main.swift"
sources=()
for file in Sources/*.swift Sources/*/*.swift; do
    if [[ "$file" != Sources/main.swift ]]; then sources+=("$file"); fi
done
swiftc -D VEYL_STATIC_RENDER -target "$(uname -m)-apple-macos13.0" \
    -module-cache-path "$work/cache" "$@" "${sources[@]}" "$work/main.swift" -o "$work/interface"
"$work/interface"
