#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
: "${DEVELOPER_ID:?Set your Developer ID Application identity}"
: "${NOTARY_PROFILE:?Set your notarytool keychain profile}"
export DEVELOPER_ID NOTARY_PROFILE
./build.sh OTHER_CODE_SIGN_FLAGS=--timestamp CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO
./test.sh
./Tools/package.sh
