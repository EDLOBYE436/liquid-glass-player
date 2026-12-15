#!/usr/bin/env bash
# Builds a release IPA for the Liquid Glass player.
#
# Requires macOS with Xcode 15+, CocoaPods and an Apple developer team set in
# Xcode: ios/Runner.xcworkspace -> Runner target -> Signing & Capabilities.
set -euo pipefail

cd "$(dirname "$0")"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "iOS builds require macOS with Xcode. This host is $(uname -s)." >&2
  exit 1
fi

if ! command -v flutter >/dev/null 2>&1; then
  echo "flutter is not on PATH." >&2
  exit 1
fi

if [[ ! -d ios ]]; then
  echo "ios/ is missing. Run bootstrap first (on any OS, it generates the Xcode project)." >&2
  exit 1
fi

flutter pub get
(cd ios && pod install --repo-update)
flutter build ipa --release

echo
echo "IPA: build/ios/ipa/"
