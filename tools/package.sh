#!/bin/sh
set -eu
asm=$1
dex=$2
bionic=$3
signer=$4
lib=$5
abi=$6
sdk=$7
package=$8
name=$9
apk=${10}

stage=$(mktemp -d .zig-cache/apk.XXXXXXXX)
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/lib/$abi" "$stage/assets/licenses" "$stage/res/drawable"
cp "$lib" "$stage/lib/$abi/lib$name.so"
cp LICENSE "$stage/assets/licenses/gabriel-android.txt"
cp "${11}/LICENSE" "$stage/assets/licenses/gabriel.txt"
cp "${12}/LICENSE" "$stage/assets/licenses/raylib.txt"
cp NOTICE android/glue/LICENSE-2.0.txt "$stage/assets/licenses/"
cp android/glue/NOTICE "$stage/assets/licenses/native-app-glue.txt"
cp "$bionic/LICENSE" "$stage/assets/licenses/zig-bionic.txt"
# The imported CRT sources retain the individual redistribution notices.
for file in "$bionic"/crt/*; do
    if grep -q 'Copyright (C)' "$file"; then
        basename "$file"
        sed -n '1,/\*\//p' "$file"
    fi
done > "$stage/assets/licenses/bionic-crt.txt"
cp android/icon.png "$stage/res/drawable/"
cp android/*.asm android/*.inc "$stage/"
ln -s "$(realpath "$dex")" "$stage/dex"
printf "MIN_SDK = %s\nAPP_PACKAGE := '%s'\nLIBRARY := '%s'\n" "$sdk" "$package" "$name" > "$stage/config.inc"

"$asm" "$stage/manifest.asm" "$stage/AndroidManifest.xml"
"$asm" "$stage/resources.asm" "$stage/resources.arsc"
(
    cd "$stage"
    # First entry, 30-byte header + 14-byte name, no extra fields. Android
    # requires resources.arsc to be uncompressed and four-byte aligned.
    zip -qX0 unsigned.apk resources.arsc
    zip -qX9 unsigned.apk AndroidManifest.xml "lib/$abi/lib$name.so" res/drawable/icon.png assets/licenses/*
)

umask 077
mkdir -p .keys
(
    flock 9
    if [ ! -e .keys/debug ]; then
        mkdir "$stage/key"
        "$signer" keygen -k "$stage/key/key.pk8" -c "$stage/key/cert.der" -n debug -d 3650
        mv "$stage/key" .keys/debug
    fi
) 9>.keys/lock
"$signer" sign -i "$stage/unsigned.apk" -o "$apk" -k .keys/debug/key.pk8 -c .keys/debug/cert.der -s v2
