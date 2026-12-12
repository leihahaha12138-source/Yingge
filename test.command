#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
temp_dir="$(mktemp -d)"
trap 'rm -rf "$temp_dir"' EXIT
export FRAMEBOOK_TEST_DIR="$temp_dir/fixtures"
mkdir -p "$FRAMEBOOK_TEST_DIR"
files=(Model.swift Layout.swift Douban.swift Render.swift)
if [[ -f Artwork.swift ]]; then files+=(Artwork.swift); fi
/usr/bin/xcrun swiftc -swift-version 5 -target arm64-apple-macosx14.0 -module-cache-path "$temp_dir/modules" "$files[@]" Tests/Tests.swift -o "$temp_dir/tests"
"$temp_dir/tests"
