#!/bin/bash
# Selects the requested Xcode version without sudo via DEVELOPER_DIR.
#   ci/xcode.sh 27.2   selects Xcode 27.2 (or fails with a clear list of installed versions)
#   ci/xcode.sh        selects the newest finished Xcode on this Mac
set -euo pipefail

want="${1:-}"
best=""
best_version=""
found=""

for app in "${CI_APPLICATIONS:-/Applications}"/Xcode*.app; do
  [ -d "$app/Contents/Developer" ] || continue
  real="$(cd "$app" && pwd -P)"
  version="$(plutil -extract CFBundleShortVersionString raw "$real/Contents/version.plist" 2>/dev/null)" || continue
  case "${real##*/}" in *[Bb]eta* | *[Cc]andidate*) continue ;; esac
  case "$found " in *" $version "*) ;; *) found="$found $version" ;; esac

  if [ -n "$want" ]; then
    case "$version" in
      "$want"|"$want".*) ;;
      *) continue ;;
    esac
  fi

  newest="$(printf '%s\n%s\n' "$best_version" "$version" | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)"
  if [ "$newest" != "$best_version" ]; then
    best="$real"
    best_version="$version"
  fi
done

if [ -z "$best" ]; then
  echo "Error: no finished Xcode${want:+ $want} found. Installed finished versions:${found:- none}." >&2
  exit 1
fi

dev_dir="$best/Contents/Developer"
if [ -n "${GITHUB_ENV:-}" ]; then
  printf 'DEVELOPER_DIR=%s\n' "$dev_dir" >> "$GITHUB_ENV"
fi
export DEVELOPER_DIR="$dev_dir"
echo "Selected Xcode $best_version ($dev_dir)"
if [ -z "${CI_APPLICATIONS:-}" ]; then
  xcodebuild -version
fi
