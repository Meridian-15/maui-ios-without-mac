#!/bin/bash
# Builds the .NET MAUI app for the iPhone simulator, launches it, and saves build/simulator.png.
# Needs no Apple account and no signing secrets.
set -euo pipefail

project="${1:-TinyMaui/TinyMaui.csproj}"
tfm="${2:-net11.0-ios}"
rid="${3:-iossimulator-arm64}"

echo "=== Building $project for $tfm ($rid) ==="
dotnet build "$project" -f "$tfm" -p:TargetFramework="$tfm" -c Debug -r "$rid"

project_dir="$(dirname "$project")"
app="$(find "$project_dir/bin/Debug/$tfm" -maxdepth 4 -name "*.app" -type d | head -n 1)"
if [ -z "$app" ] || [ ! -d "$app" ]; then
  echo "Error: simulator .app bundle not found under $project_dir/bin/Debug/$tfm" >&2
  exit 1
fi
echo "Found app bundle: $app"

bundle_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")"
if [ -z "$bundle_id" ]; then
  echo "Error: could not read CFBundleIdentifier from $app/Info.plist" >&2
  exit 1
fi

# The newest iOS with a numbered iPhone. GitHub lists some runtimes twice, and the last one can hold only an iPhone Duo,
# whose two screens stop `simctl io screenshot` until one is named.
picked="$(xcrun simctl list devices available | awk '
  /^-- / {
    runtime = $0
    sub(/^-- /, "", runtime)
    sub(/ --$/, "", runtime)
    ios = (runtime ~ /^iOS /)
    seen = 0
  }
  ios && /^ +iPhone [0-9]/ && !seen { numbered = runtime "|" $0; seen = 1 }
  ios && /^ +iPhone/ { other = runtime "|" $0 }
  END { if (numbered != "") print numbered; else if (other != "") print other }
')"

runtime="${picked%%|*}"
device_line="${picked#*|}"
phone="$(printf '%s\n' "$device_line" | sed -n 's/.*(\([0-9A-F-]\{36\}\)).*/\1/p')"
device_name="$(printf '%s\n' "$device_line" | sed -e 's/^[[:space:]]*//' -e 's/ ([0-9A-F-]\{36\}).*//')"

if [ -z "$phone" ]; then
  echo "Available simulators on this Mac:" >&2
  xcrun simctl list devices available >&2 || true
  echo "Error: no available iPhone simulator found." >&2
  exit 1
fi
echo "Using simulator: $device_name ($runtime, $phone)"

probe="$(mktemp /tmp/maui-sim-probe.XXXXXX.png)"
cleanup() {
  rm -f "$probe"
  xcrun simctl shutdown "$phone" 2>/dev/null || true
}
trap cleanup EXIT

echo "=== Booting simulator ==="
xcrun simctl boot "$phone" 2>/dev/null || true
xcrun simctl bootstatus "$phone" -b

xcrun simctl status_bar "$phone" override \
  --time "9:41" \
  --batteryState charged \
  --batteryLevel 100 \
  --wifiBars 3 \
  --cellularBars 4 2>/dev/null || true

echo "=== Installing and launching $bundle_id ==="
xcrun simctl install "$phone" "$app"
xcrun simctl launch "$phone" "$bundle_id"

# Wait for the app to paint past a blank launch screen (up to ~34s).
mkdir -p build
rendered=0
sleep 4
for attempt in 1 2 3 4 5 6 7 8 9 10; do
  xcrun simctl io "$phone" screenshot --type=png "$probe" >/dev/null 2>&1 || true
  if [ -s "$probe" ] && python3 - "$probe" <<'PY'
import struct, sys, zlib

with open(sys.argv[1], 'rb') as f:
    data = f.read()
if data[:8] != b'\x89PNG\r\n\x1a\n':
    sys.exit(1)

pos = 8
w = h = bit_depth = color_type = 0
idat = bytearray()
while pos + 8 <= len(data):
    length, ctype = struct.unpack('>I4s', data[pos:pos+8])
    chunk = data[pos+8:pos+8+length]
    pos += 12 + length
    if ctype == b'IHDR':
        w, h, bit_depth, color_type = struct.unpack('>IIBB', chunk[:10])
    elif ctype == b'IDAT':
        idat.extend(chunk)
    elif ctype == b'IEND':
        break

if bit_depth != 8 or color_type not in (2, 6) or w < 10 or h < 10:
    sys.exit(0)

bpp = 3 if color_type == 2 else 4
stride = w * bpp
raw = zlib.decompress(bytes(idat))
prev = bytearray(stride)
colors = set()
y_start, y_end = int(h * 0.20), int(h * 0.80)
x_step = max(1, w // 40)
y_step = max(1, (y_end - y_start) // 40)

def paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    return b if pb <= pc else c

offset = 0
for y in range(h):
    ftype = raw[offset]
    offset += 1
    row = bytearray(raw[offset:offset+stride])
    offset += stride
    if ftype == 1:
        for i in range(bpp, stride):
            row[i] = (row[i] + row[i - bpp]) & 0xFF
    elif ftype == 2:
        for i in range(stride):
            row[i] = (row[i] + prev[i]) & 0xFF
    elif ftype == 3:
        for i in range(stride):
            left = row[i - bpp] if i >= bpp else 0
            row[i] = (row[i] + ((left + prev[i]) >> 1)) & 0xFF
    elif ftype == 4:
        for i in range(stride):
            left = row[i - bpp] if i >= bpp else 0
            up = prev[i]
            up_left = prev[i - bpp] if i >= bpp else 0
            row[i] = (row[i] + paeth(left, up, up_left)) & 0xFF
    if y_start <= y < y_end and (y - y_start) % y_step == 0:
        for x in range(int(w * 0.1), int(w * 0.9), x_step):
            idx = x * bpp
            colors.add((row[idx], row[idx + 1], row[idx + 2]))
            if len(colors) >= 5:
                sys.exit(0)
    prev = row

sys.exit(1)
PY
  then
    echo "Rendered frame detected on check $attempt."
    rendered=1
    break
  fi
  echo "Waiting for first frame (check $attempt/10)..."
  sleep 3
done

if [ "$rendered" = 1 ]; then
  sleep 2
else
  echo "Warning: screenshot still looked uniform after waiting; continuing to save screenshot."
fi

xcrun simctl io "$phone" screenshot --type=png build/simulator.png
if [ ! -s build/simulator.png ]; then
  echo "Error: build/simulator.png was not written." >&2
  exit 1
fi

ls -lh build/simulator.png
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  printf '### Simulator screenshot\n\n- Device: %s (%s)\n- Bundle ID: `%s`\n- Artifact: `ios-simulator-screenshot` (`simulator.png`)\n' \
    "$device_name" "$runtime" "$bundle_id" >> "$GITHUB_STEP_SUMMARY"
fi
