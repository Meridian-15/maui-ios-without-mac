#!/bin/bash
# Compiles an unsigned Release ios-arm64 app bundle and zips it to build/TinyMaui-unsigned.app.zip.
# Needs no Apple account and no signing secrets.
set -euo pipefail

project="${1:-TinyMaui/TinyMaui.csproj}"
tfm="${2:-net11.0-ios}"

echo "=== Building unsigned Release device bundle ($tfm, ios-arm64) ==="
dotnet build "$project" -f "$tfm" -p:TargetFramework="$tfm" -c Release -r ios-arm64 -p:EnableCodeSigning=false

project_dir="$(dirname "$project")"
app="$(find "$project_dir/bin/Release/$tfm" -maxdepth 4 -name "*.app" -type d | head -n 1)"
if [ -z "$app" ] || [ ! -d "$app" ]; then
  echo "Error: unsigned Release .app bundle not found under $project_dir/bin/Release/$tfm" >&2
  exit 1
fi

mkdir -p build
out="build/$(basename "$app" .app)-unsigned.app.zip"
rm -f "$out"
ditto -c -k --keepParent "$app" "$out"
ls -lh "$out"
