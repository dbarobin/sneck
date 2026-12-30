#!/usr/bin/env bash
# Installs the official build of XcodeGen on a GitHub runner. Homebrew has no ready-made
# package for Intel Macs and compiles it, which takes longer than everything else together.
set -euo pipefail
version=2.49.1
sha256=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b

folder="${RUNNER_TEMP:?runs on GitHub only}/xcodegen-$version"
mkdir -p "$folder"
curl -fsSL --retry 3 --max-time 120 -o "$folder/xcodegen.zip" \
  "https://github.com/yonaskolb/XcodeGen/releases/download/$version/xcodegen.zip"
echo "$sha256  $folder/xcodegen.zip" | shasum -a 256 --check
unzip -qo "$folder/xcodegen.zip" -d "$folder"
"$folder/xcodegen/bin/xcodegen" --version
echo "$folder/xcodegen/bin" >> "$GITHUB_PATH"
