#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
output="$PWD/映格2.app"
if [[ $# -ge 1 ]]; then output="$1"; fi
if [[ -e "$output" ]]; then
    echo "目标已存在，请先移走旧的应用，或指定新的输出路径。"
    exit 1
fi
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
mac="$scratch/映格2.app/Contents"
mkdir -p "$mac/MacOS" "$mac/Resources"
/usr/bin/xcrun swiftc -O -whole-module-optimization -file-prefix-map "$PWD"=. -debug-prefix-map "$PWD"=. -swift-version 5 -target arm64-apple-macosx14.0 -module-cache-path "$scratch/modules" ./*.swift -o "$mac/MacOS/Framebook"
cp Assets/Info.plist "$mac/Info.plist"
cp Assets/Framebook.icns Assets/SampleBoard.png "$mac/Resources/"
/usr/bin/codesign --force --sign - --timestamp=none "$scratch/映格2.app"
/usr/bin/codesign --verify --strict "$scratch/映格2.app"
ditto "$scratch/映格2.app" "$output"
echo "已生成 $output"
