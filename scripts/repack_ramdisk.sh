#!/usr/bin/env bash
# Fast local rebuild of the recovery when only ramdisk files change: init rc files, the fstab,
# vendor.prop values or blobs under recovery/root. It takes the last recovery image built by
# the CI, appends the changed files of this device tree to its ramdisk and signs the result
# again; no Android tree is needed. A change to BoardConfig.mk flags (TW_*, crypto) or to the
# recovery sources still needs the CI build.
# By At30c, Apache-2.0.
#
# How the ramdisk is edited: GNU cpio appends entries (-A) with owner 0:0 (-R), without root;
# the kernel initramfs unpacker processes entries in order, so a later entry replaces the
# earlier file of the same path. Only files that differ from the base are appended, plus the
# directories the base does not have. The boot header (os_version/patch level, cmdline, dtb,
# recovery dtbo) is kept by HyOS990 scripts/bootimg.sh boot-repack, and the AVB hash footer is
# redone by avbroot with the HyOS990 AVB key (scripts/avb.sh: the private release key when present,
# otherwise the AOSP testkey_rsa4096 the CI build uses).
#
# Usage: scripts/repack_ramdisk.sh y2s|y2slte [--base IMAGE] [--output IMAGE] [--compress keep|xz|gzip|lz4]
#        HYOS990_DIR (default ../HyOS990) supplies bootimg.sh, avbroot and the key.
set -Eeuo pipefail
root=$(cd -- "${BASH_SOURCE[0]%/*}/.." && pwd)
fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }
variant='' base='' output='' compress=keep
while (( $# )); do
    case $1 in
        y2s|y2slte) variant=$1; shift ;;
        --base|--output|--compress)
            (( $# >= 2 )) || fail "missing value for $1"
            case $1 in --base) base=$2 ;; --output) output=$2 ;; --compress) compress=$2 ;; esac
            shift 2 ;;
        -h|--help) sed -n '16,17p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) fail "unknown option: $1" ;;
    esac
done
[[ -n $variant ]] || fail 'give the variant: y2s or y2slte'
hyos=$(cd -- "${HYOS990_DIR:-$root/../HyOS990}" && pwd)
bootimg="$hyos/scripts/bootimg.sh"
avbroot="$hyos/out/tools/avb/bin/avbroot"
# AVB key of HyOS990 scripts/avb.sh: its private release key (HYOS_KEYS_DIR/avb.pem) when present,
# otherwise the AOSP testkey_rsa4096 the CI build uses. Recovery AVB is not enforced while the
# vbmeta keeps verification disabled (flags 3).
key=$(bash "$hyos/scripts/avb.sh" key 2>/dev/null) || fail 'cannot prepare the AVB key (HyOS990 scripts/avb.sh key)'
pubkey=$(bash "$hyos/scripts/avb.sh" pubkey 2>/dev/null) || fail 'cannot prepare the AVB public key'
for t in "$bootimg" "$avbroot" "$key"; do [[ -e $t ]] || fail "missing $t"; done
for t in cpio xz gzip lz4 cmp sha256sum; do command -v "$t" >/dev/null || fail "missing tool: $t"; done
if [[ -z $base ]]; then
    # Newest CI artifact that has this variant (out/run-<id>/OrangeFox_y2s/...).
    base=$(ls -1d "$root"/out/run-*/OrangeFox_y2s/OrangeFox_"$variant"_recovery.img 2>/dev/null \
        | sort -t- -k2,2n | tail -1)
    [[ -n $base ]] || fail "no CI recovery image for $variant under $root/out/run-*/; pass --base"
fi
[[ -f $base ]] || fail "base image missing: $base"
# The header is kept from the base, so it must already carry the os_version and patch level of
# BoardConfig.mk: the TEEGRIS keymaster binds the vold keys to them (see BoardConfig.mk).
board="$root/device/samsung/y2s/BoardConfig.mk"
want_os=$(sed -n 's/.*--os_version \([0-9.]*\).*/\1/p' "$board")
want_patch=$(sed -n 's/^PLATFORM_SECURITY_PATCH := \([0-9]*-[0-9]*\)-.*/\1/p' "$board")
v=$(od -An -tu4 -j 44 -N 4 -- "$base" | tr -d ' ')
osv=$(( v >> 11 )) pl=$(( v & 2047 ))
have_os=$(( osv >> 14 )).$(( (osv >> 7) & 127 )).$(( osv & 127 ))
have_patch=$(printf '%04d-%02d' $(( 2000 + (pl >> 4) )) $(( pl & 15 )))
[[ $have_os == "$want_os" && $have_patch == "$want_patch" ]] || \
    fail "base header is $have_os/$have_patch, BoardConfig.mk wants $want_os/$want_patch; build it in the CI first"
stamp=$(date -u +%Y%m%dT%H%M%SZ)
work="$root/out/repack/$variant-$stamp"
output=${output:-$work/OrangeFox_${variant}_recovery.img}
mkdir -p -- "$work"
printf 'Base: %s\n' "$base"

# 1. Unpack the boot image and the ramdisk.
bash "$bootimg" boot-unpack "$base" "$work/img" >/dev/null
rd="$work/img/ramdisk"
case $(od -An -tx1 -N6 -- "$rd" | tr -d ' ') in
    fd377a585a00*) format=xz;   xz -dc -- "$rd" > "$work/ramdisk.cpio" ;;
    1f8b*)         format=gzip; gzip -dc -- "$rd" > "$work/ramdisk.cpio" ;;
    02214c18*)     format=lz4;  lz4 -dc -- "$rd" > "$work/ramdisk.cpio" ;;
    *) fail 'unknown ramdisk compression' ;;
esac
cpio -it --quiet < "$work/ramdisk.cpio" | LC_ALL=C sort > "$work/base.list"

# 2. Stage the files as the build places them: recovery/root at the ramdisk root,
#    recovery.fstab at system/etc, vendor.prop values merged into prop.default.
dev="$root/device/samsung/y2s"
st="$work/stage"
mkdir -p -- "$st/system/etc"
cp -a -- "$dev/recovery/root/." "$st/"
cp -- "$dev/recovery.fstab" "$st/system/etc/recovery.fstab"
# Modes do not come from the working tree as is: init skips an rc file that is group or world
# writable ("insecure file"), which left the whole device rc unread on 29/11/2026 (splash stayed
# on, no TEE, USB loop). Directories 0755, executables 0755, other files 0644.
find "$st" -type d -exec chmod 0755 {} +
find "$st" -type f -perm /0111 -exec chmod 0755 {} +
find "$st" -type f ! -perm /0111 -exec chmod 0644 {} +
(cd "$work" && cpio -i --quiet --to-stdout prop.default < ramdisk.cpio) > "$work/prop.default"
props=$(cp -- "$work/prop.default" "$st/prop.default"
    while IFS= read -r line; do
        [[ $line =~ ^[[:space:]]*(#|$) ]] && continue
        k=${line%%=*}
        if grep -q -- "^${k//./\\.}=" "$st/prop.default"; then
            KEY=$k LINE=$line awk -F= '$1 == ENVIRON["KEY"] { print ENVIRON["LINE"]; next } { print }' \
                "$st/prop.default" > "$work/prop.tmp" && cat -- "$work/prop.tmp" > "$st/prop.default"
        else
            printf '%s\n' "$line" >> "$st/prop.default"
        fi
    done < "$dev/vendor.prop"; echo ok)
[[ $props == ok ]] || fail 'could not merge vendor.prop'

# 3. Keep only what differs from the base, plus the directories it lacks.
: > "$work/append.list"
(cd "$st" && find . -mindepth 1 | sed 's|^\./||' | LC_ALL=C sort) > "$work/stage.list"
while IFS= read -r p; do
    if [[ -d $st/$p && ! -L $st/$p ]]; then
        grep -Fxq -- "$p" "$work/base.list" || echo "$p" >> "$work/append.list"
    elif grep -Fxq -- "$p" "$work/base.list"; then
        (cd "$work" && cpio -i --quiet --to-stdout -- "$p" < ramdisk.cpio) > "$work/orig.tmp"
        cmp -s -- "$work/orig.tmp" "$st/$p" || echo "$p" >> "$work/append.list"
    else
        echo "$p" >> "$work/append.list"
    fi
done < "$work/stage.list"
count=$(wc -l < "$work/append.list")
(( count > 0 )) || fail 'nothing differs from the base image'
printf 'Appending %s entries:\n' "$count"; sed 's/^/  /' "$work/append.list"
(cd "$st" && cpio -o -A -H newc -R 0:0 --quiet -F "$work/ramdisk.cpio" < "$work/append.list")

# 4. Compress as the base was (or as --compress asks), repack with the same header and sign.
case $compress in keep) ;; xz|gzip|lz4) format=$compress ;; *) fail "unknown --compress: $compress" ;; esac
case $format in
    xz)   xz -f -c --check=crc32 --lzma2=dict=32MiB < "$work/ramdisk.cpio" > "$work/ramdisk.new" ;;
    gzip) gzip -9 -n -c < "$work/ramdisk.cpio" > "$work/ramdisk.new" ;;
    lz4)  lz4 -l -12 --favor-decSpeed -c < "$work/ramdisk.cpio" > "$work/ramdisk.new" ;;
esac
bash "$bootimg" boot-repack "$base" "$work/raw.img" --ramdisk "$work/ramdisk.new" >/dev/null
"$avbroot" avb unpack -q -i "$base" --output-info "$work/avb.toml" --no-output-raw
"$avbroot" avb pack -q -o "$output" --input-info "$work/avb.toml" --input-raw "$work/raw.img" -k "$key"
"$avbroot" avb verify -i "$output" -p "$pubkey" >/dev/null
printf 'Ramdisk %s: %s -> %s bytes.\n' "$format" "$(stat -c %s -- "$rd")" "$(stat -c %s -- "$work/ramdisk.new")"
printf 'Output: %s (%s bytes)\n' "$output" "$(stat -c %s -- "$output")"
(cd "${output%/*}" && sha256sum -- "${output##*/}")
