#!/bin/sh
# Host-side structural checks. No Android tools required.
set -eu
apk=$1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
unzip -tq "$apk"
unzip -Z1 "$apk" > "$tmp/entries"
grep -Fxq 'assets/licenses/gabriel-android.txt' "$tmp/entries"
unzip -p "$apk" assets/licenses/gabriel-android.txt | cmp - "$(dirname "$0")/../LICENSE"
for f in AndroidManifest.xml resources.arsc res/drawable/icon.png assets/licenses/gabriel.txt assets/licenses/raylib.txt; do
    grep -Fxq "$f" "$tmp/entries"
done
! grep -Eq '^classes[0-9]*\.dex$' "$tmp/entries" || exit 1
test "$(grep -c '^lib/' "$tmp/entries")" = 1
so=$(grep -E '^lib/(arm64-v8a|x86_64)/libgabriel\.so$' "$tmp/entries")
unzip -p "$apk" "$so" > "$tmp/gabriel.so"
readelf -Whld --dyn-syms "$tmp/gabriel.so" > "$tmp/elf"
case "$so" in
    lib/arm64-v8a/*) grep -q 'Machine:.*AArch64' "$tmp/elf" ;;
    lib/x86_64/*) grep -q 'Machine:.*X86-64' "$tmp/elf" ;;
esac
grep -Eq 'GLOBAL +DEFAULT +[0-9]+ +ANativeActivity_onCreate$' "$tmp/elf"
awk '/^  LOAD / { n++; if ($NF != "0x4000" && $NF != "0x10000") exit 1 } END { if (!n) exit 1 }' "$tmp/elf"
for system in android log EGL GLESv2 dl m c; do
    grep -Fq "Shared library: [lib$system.so]" "$tmp/elf"
done
# Confirm the Android controls and tilt sensor imports are in the final link.
for symbol in AMotionEvent_getPointerId ASensorEventQueue_getEvents; do
    grep -Eq "UND +$symbol(@.*)?$" "$tmp/elf"
done
echo "$so passed NativeActivity, ABI and alignment checks"
if command -v apksigner >/dev/null; then
    apksigner verify --verbose --min-sdk-version 29 "$apk"
fi
if command -v zipalign >/dev/null; then
    zipalign -c -P 16 4 "$apk"
fi
