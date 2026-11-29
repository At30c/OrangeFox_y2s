#!/usr/bin/env bash
# Copies the Samsung TEEGRIS and keymaster 4.0 blobs that the recovery needs for metadata/FBE
# decryption from the LineageOS 24.0 y2s vendor extracted by HyOS990
# (scripts/lineage_vendor.sh) into device/samsung/y2s/recovery/root/vendor/, with hashes.
# By At30c, Apache-2.0. The blobs themselves are Samsung proprietary files shipped in the
# official LineageOS y2s build; they are copied unchanged.
#
# Only the keymaster path is imported (stage 1: metadata encryption and DE storage). The
# LineageOS gatekeeper is AIDL and needs libbinder_ndk symbols newer than this recovery's
# (LIBBINDER_NDK36), so CE storage behind a lock screen credential is out of scope here.
#
# Usage: scripts/import_tee.sh [HYOS990_DIR]
set -Eeuo pipefail
root=$(cd -- "${BASH_SOURCE[0]%/*}/.." && pwd)
hyos=${1:-$root/../HyOS990}
dst="$root/device/samsung/y2s/recovery/root/vendor"
shopt -s nullglob
vendors=("$hyos"/out/extract/lineage/y2s/*/fs/vendor)
(( ${#vendors[@]} == 1 )) || {
    echo "Error: expected one LineageOS y2s vendor under $hyos/out/extract/lineage/y2s (found ${#vendors[@]})" >&2
    exit 1
}
src=${vendors[0]}
build=${src%/fs/vendor}; build=${build##*/}

bins=(bin/tzdaemon bin/tzts_daemon bin/hw/android.hardware.keymaster@4.0-service.samsung)
# Dependency closure of the three binaries inside the vendor (system libraries such as libc,
# liblog, libbinder_ndk and libvndksupport come from the recovery itself).
libs=(android.hardware.keymaster@3.0.so android.hardware.keymaster@4.0.so
      android.hardware.keymaster@4.1.so libbase.so libc++.so libcppbor.so libcppcose_rkp.so
      libcrypto-v33.so libcrypto.so libcutils.so libhardware.so libhidlbase.so libkeymaster4.so
      libkeymaster4_1support.so libkeymaster4support.so libkeymaster_helper.so
      libkeymaster_messages.so libkeymaster_portable.so libpuresoftkeymasterdevice.so
      libskeymaster4device.so libsoft_attestation_cert.so libteecl.so libutils.so libuuid.so)
# Trusted applications (names are ASCII in hex): the two root tasks, "SKM", "KEYMST", "STIMER",
# the ffffffff-...-30 task and the TA drivers.
tas=(tee/00000000-0000-0000-0000-000000010081 tee/00000000-0000-0000-0000-000000020081
     tee/00000000-0000-0000-0000-000000534b4d tee/00000000-0000-0000-0000-4b45594d5354
     tee/00000000-0000-0000-0000-5354494d4552 tee/ffffffff-0000-0000-0000-000000000030)
for f in "$src"/tee/driver/*; do tas+=("tee/driver/${f##*/}"); done

files=("${bins[@]}" "${libs[@]/#/lib64/}" "${tas[@]}")
for f in "${files[@]}"; do
    [[ -f $src/$f ]] || { echo "Error: missing $src/$f" >&2; exit 1; }
done
rm -rf -- "$dst/bin" "$dst/lib64" "$dst/tee"
for f in "${files[@]}"; do
    install -D -m "$([[ $f == bin/* ]] && echo 0755 || echo 0644)" -- "$src/$f" "$dst/$f"
done
(cd "$dst" && sha256sum -- "${files[@]}") > "$dst/TEE-SHA256SUMS"
printf 'origin=HyOS990 out/extract/lineage/y2s/%s/fs/vendor\nfiles=%s\n' "$build" "${#files[@]}" \
    > "$dst/TEE-ORIGIN"
printf 'Imported %s files from %s (%s bytes).\n' "${#files[@]}" "$build" \
    "$(cd "$dst" && du -cb -- "${files[@]}" | tail -1 | cut -f1)"
