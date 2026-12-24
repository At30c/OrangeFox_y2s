#!/usr/bin/env bash
# Copies the LineageOS kernel built by HyOS990 (scripts/lineage_kernel.sh) into
# device/samsung/y2s/prebuilt/<variant>/ with its origin and hashes.
# HyOS990 builds one Image for both S20+ models: its y2slte output also carries the y2s DTBO
# (dtbo-y2s.img), which the y2s variant takes when it is there (out-lineage/y2s is no longer built).
# By At30c, Apache-2.0.
#
# Usage: scripts/import_kernel.sh y2s|y2slte [HYOS990_DIR]
set -Eeuo pipefail
root=$(cd -- "${BASH_SOURCE[0]%/*}/.." && pwd)
variant=${1:?Usage: scripts/import_kernel.sh y2s|y2slte [HYOS990_DIR]}
[[ $variant == y2s || $variant == y2slte ]] || { echo "Error: unknown variant: $variant" >&2; exit 2; }
hyos=${2:-$root/../HyOS990}
src="$hyos/out/kernel/out-lineage/$variant" dtbo=dtbo.img
if [[ $variant == y2s && -f $hyos/out/kernel/out-lineage/y2slte/dtbo-y2s.img ]]; then
    src="$hyos/out/kernel/out-lineage/y2slte" dtbo=dtbo-y2s.img
fi
dst="$root/device/samsung/y2s/prebuilt/$variant"
for f in Image dtb.img "$dtbo" origin.txt SHA256SUMS; do
    [[ -f $src/$f ]] || { echo "Error: missing $src/$f (build it with HyOS990 scripts/lineage_kernel.sh $variant)" >&2; exit 1; }
done
(cd "$src" && sha256sum -c --quiet SHA256SUMS) || { echo "Error: $src does not match its SHA256SUMS" >&2; exit 1; }
mkdir -p "$dst"
cp -- "$src"/{Image,dtb.img,origin.txt} "$dst/"
cp -- "$src/$dtbo" "$dst/dtbo.img"
if [[ $dtbo != dtbo.img ]]; then
    sed -i "s/^device=.*/device=$variant (Image and dtb.img of the y2slte build, dtbo.img is its $dtbo)/" "$dst/origin.txt"
fi
(cd "$dst" && sha256sum Image dtb.img dtbo.img > SHA256SUMS)
printf 'Imported %s from %s:\n' "$variant" "$src"
cat "$dst/SHA256SUMS"
