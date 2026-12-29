#!/bin/bash
# Self-tests ci/xcode.sh, ci/install-dotnet.sh, ci/simulator.sh, ci/build-unsigned.sh,
# TinyMaui/Platforms/iOS/Info.plist, and .github/workflows/ios.yml with stand-in tools.
# Needs no Apple account, no .NET SDK, and no simulator.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

box="$(mktemp -d "${TMPDIR:-/tmp}/maui-selftest.XXXXXX")"
trap 'rm -rf "${box:?}"' EXIT

ok() { echo "ok      $1"; }
no() { printf 'NOT OK  %s\n%s\n' "$1" "$(sed 's/^/        /' "${2:-/dev/null}")"; touch "$box/failed"; }

# 1. Syntax checks on all scripts
for s in ci/*.sh; do
  if bash -n "$s" >"$box/syntax.log" 2>&1; then
    ok "bash -n $s"
  else
    no "bash -n $s" "$box/syntax.log"
  fi
done

# 2. Info.plist lint + required Xcode 27 UIScene and export compliance keys
if plutil -lint TinyMaui/Platforms/iOS/Info.plist >"$box/plist.log" 2>&1; then
  ok "plutil -lint TinyMaui/Platforms/iOS/Info.plist"
else
  no "plutil -lint TinyMaui/Platforms/iOS/Info.plist" "$box/plist.log"
fi

if plutil -extract UIApplicationSceneManifest.UISceneConfigurations.UIWindowSceneSessionRoleApplication.0.UISceneDelegateClassName raw TinyMaui/Platforms/iOS/Info.plist 2>/dev/null | grep -qx "SceneDelegate" \
   && plutil -extract ITSAppUsesNonExemptEncryption raw TinyMaui/Platforms/iOS/Info.plist 2>/dev/null | grep -qx "false"; then
  ok "Info.plist has SceneDelegate and ITSAppUsesNonExemptEncryption=false"
else
  no "Info.plist missing UIScene or ITSAppUsesNonExemptEncryption" TinyMaui/Platforms/iOS/Info.plist
fi

# 3. Workflow YAML validity
if python3 -c 'import yaml, pathlib; d = yaml.safe_load(pathlib.Path(".github/workflows/ios.yml").read_text()); assert "simulator" in d["jobs"] and "unsigned" in d["jobs"]' >"$box/yaml.log" 2>&1; then
  ok ".github/workflows/ios.yml parses cleanly"
else
  no ".github/workflows/ios.yml parse" "$box/yaml.log"
fi

# 4. ci/xcode.sh picks finished 27.2, skips Release Candidate symlink, reports missing 28
mkdir -p "$box/apps"
for one in 26.6 27.1 27.2 "27.3 Release_Candidate"; do
  name="$box/apps/Xcode_${one// /_}.app"
  mkdir -p "$name/Contents/Developer"
  plutil -create xml1 "$name/Contents/version.plist"
  plutil -insert CFBundleShortVersionString -string "${one%% *}" "$name/Contents/version.plist"
done
ln -s "$box/apps/Xcode_27.3_Release_Candidate.app" "$box/apps/Xcode_27.3.app"

if CI_APPLICATIONS="$box/apps" GITHUB_ENV="$box/xcode.env" ci/xcode.sh 27.2 >"$box/xcode.log" 2>&1 \
   && grep -q 'Xcode_27.2.app/Contents/Developer$' "$box/xcode.env"; then
  ok "ci/xcode.sh 27.2 picks finished Xcode 27.2"
else
  no "ci/xcode.sh 27.2" "$box/xcode.log"
fi

if CI_APPLICATIONS="$box/apps" GITHUB_ENV="$box/xcode-latest.env" ci/xcode.sh >"$box/xcode-latest.log" 2>&1 \
   && grep -q 'Xcode_27.2.app/Contents/Developer$' "$box/xcode-latest.env"; then
  ok "ci/xcode.sh skips Release Candidate symlink"
else
  no "ci/xcode.sh skips RC" "$box/xcode-latest.log"
fi

if CI_APPLICATIONS="$box/apps" ci/xcode.sh 28 >"$box/xcode28.log" 2>&1; then
  no "ci/xcode.sh 28 should fail" "$box/xcode28.log"
elif grep -q "no finished Xcode 28 found" "$box/xcode28.log"; then
  ok "ci/xcode.sh reports missing version clearly"
else
  no "ci/xcode.sh missing version message" "$box/xcode28.log"
fi

# 5. ci/install-dotnet.sh rejects missing arguments
if ci/install-dotnet.sh >"$box/install.log" 2>&1; then
  no "ci/install-dotnet.sh without args should fail" "$box/install.log"
else
  ok "ci/install-dotnet.sh validates required args"
fi

# 6. Stand-in dotnet + xcrun test for ci/simulator.sh and ci/build-unsigned.sh with spaced app name
mkdir -p "$box/work/My App" "$box/bin"
cp TinyMaui/TinyMaui.csproj "$box/work/My App/My App.csproj"
cp -R "$PWD/ci" "$box/work/ci"

cat > "$box/bin/dotnet" <<'STUB'
#!/bin/bash
set -euo pipefail
# Stub dotnet build: creates a synthetic "My App.app" bundle for Debug or Release
proj="$2"
cfg="Debug"
tfm="net11.0-ios"
rid="iossimulator-arm64"
while [ $# -gt 0 ]; do
  case "$1" in
    -c) cfg="$2"; shift 2 ;;
    -f) tfm="$2"; shift 2 ;;
    -r) rid="$2"; shift 2 ;;
    *) shift ;;
  esac
done
dir="$(dirname "$proj")/bin/$cfg/$tfm/$rid/My App.app"
mkdir -p "$dir"
cat > "$dir/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>dev.roomier.myapp</string>
<key>CFBundleExecutable</key><string>My App</string>
</dict></plist>
PLIST
printf 'stub' > "$dir/My App"
STUB
chmod +x "$box/bin/dotnet"

cat > "$box/bin/xcrun" <<'STUB'
#!/bin/bash
set -euo pipefail
shift # simctl
case "$1" in
  list)
    cat <<'OUT'
== Devices ==
-- iOS 27.2 --
    iPhone 18 Pro (11111111-2222-3333-4444-555555555555) (Shutdown)
OUT
    ;;
  boot|bootstatus|status_bar|install|launch)
    echo "stub simctl $*"
    ;;
  shutdown)
    echo "shutdown $2" >> "$STUB_SHUTDOWN_LOG"
    ;;
  io)
    out="${@: -1}"
    python3 - "$out" <<'PY'
import struct, sys, zlib
w, h = 40, 40
raw = bytearray()
for y in range(h):
    raw.append(0)
    for x in range(w):
        raw.extend((x * 6 % 256, y * 6 % 256, (x + y) * 3 % 256))
def chunk(t, d):
    return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(bytes(raw))) + chunk(b'IEND', b'')
open(sys.argv[1], 'wb').write(png)
PY
    ;;
esac
STUB
chmod +x "$box/bin/xcrun"

cat > "$box/bin/sleep" <<'STUB'
#!/bin/bash
exit 0
STUB
chmod +x "$box/bin/sleep"

if (cd "$box/work" && PATH="$box/bin:$PATH" STUB_SHUTDOWN_LOG="$box/shutdown.log" GITHUB_STEP_SUMMARY="$box/sim.summary" ci/simulator.sh "My App/My App.csproj" net11.0-ios iossimulator-arm64) >"$box/sim.log" 2>&1 \
   && [ -s "$box/work/build/simulator.png" ] \
   && grep -q 'shutdown 11111111-2222-3333-4444-555555555555' "$box/shutdown.log"; then
  ok "ci/simulator.sh handles spaced app name, detects frame, writes PNG, shuts down"
else
  no "ci/simulator.sh dry-run" "$box/sim.log"
fi

if (cd "$box/work" && PATH="$box/bin:$PATH" ci/build-unsigned.sh "My App/My App.csproj" net11.0-ios) >"$box/unsigned.log" 2>&1 \
   && [ -s "$box/work/build/My App-unsigned.app.zip" ]; then
  ok "ci/build-unsigned.sh handles spaced app name and zips bundle"
else
  no "ci/build-unsigned.sh dry-run" "$box/unsigned.log"
fi

# 7. README checks: no 12 GB, no virtual, no broken git update-index
if grep -qE '12 GB|git update-index' README.md || grep -qi 'virtual' README.md; then
  no "README policy check (found 12 GB, virtual, or git update-index)" README.md
else
  ok "README passes policy checks (no 12 GB, no virtual, no git update-index)"
fi

if [ -e "$box/failed" ]; then
  exit 1
fi
echo "All self-tests passed."
