#!/usr/bin/env bash
# Copies the Samsung TEEGRIS and keymaster 4.0 blobs that the recovery needs for metadata/FBE
# decryption from the LineageOS 24.0 y2s vendor extracted by HyOS990
# (scripts/lineage_vendor.sh) into device/samsung/y2s/recovery/root/vendor/, with hashes.
# By At30c, Apache-2.0. The blobs themselves are Samsung proprietary files shipped in the
# official LineageOS y2s build; they are copied unchanged.
#
# Stage 1 (metadata encryption and DE storage) needs the keymaster. Stage 2 (CE storage behind a
# lock screen credential) adds a gatekeeper: the LineageOS one is AIDL and needs libbinder_ndk
# symbols newer than this recovery's (LIBBINDER_NDK36), so its TEEGRIS backend is rebuilt as a
# HIDL 1.0 service by HyOS990 scripts/gatekeeper_build.sh, see below.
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

# The keymaster service only registers after the StrongBox instance (it retries for ~10 s
# otherwise), so the StrongBox service comes too; its libraries are a subset of the set below.
bins=(bin/tzdaemon bin/tzts_daemon bin/hw/android.hardware.keymaster@4.0-service.samsung
      bin/hw/android.hardware.keymaster@4.0_strongbox-service)
# Dependency closure of the binaries inside the vendor (system libraries such as libc,
# liblog, libbinder_ndk and libvndksupport come from the recovery itself).
libs=(android.hardware.keymaster@3.0.so android.hardware.keymaster@4.0.so
      android.hardware.keymaster@4.1.so libbase.so libc++.so libcppbor.so libcppcose_rkp.so
      libcrypto-v33.so libcrypto.so libcutils.so libhardware.so libhidlbase.so libkeymaster4.so
      libkeymaster4_1support.so libkeymaster4support.so libkeymaster_helper.so
      libkeymaster_messages.so libkeymaster_portable.so libpuresoftkeymasterdevice.so
      libskeymaster4device.so libsoft_attestation_cert.so libteecl.so libutils.so libuuid.so
      libgatekeeper.so)
# Trusted applications (names are ASCII in hex): the two root tasks, "SKM", "KEYMST", "STIMER",
# the ffffffff-...-30 task, "SBXPXY" (StrongBox proxy), "GATEKE" (gatekeeper), the ICCC TA
# ("\0STST\xab", 30/11/2026: without it the keymaster has no root of trust and takes the recovery
# security_patch prop as the current OS patch level, while the system keymaster, with ICCC, binds
# the keys to 2048-00, so metadata decryption failed with key_os_patchlevel > _os_patchlevel) and the
# TA drivers.
tas=(tee/00000000-0000-0000-0000-000000010081 tee/00000000-0000-0000-0000-000000020081
     tee/00000000-0000-0000-0000-000000534b4d tee/00000000-0000-0000-0000-4b45594d5354
     tee/00000000-0000-0000-0000-5354494d4552 tee/ffffffff-0000-0000-0000-000000000030
     tee/00000000-0000-0000-0000-534258505859 tee/00000000-0000-0000-0000-474154454b45
     tee/00000000-0000-0000-0000-0053545354ab)
for f in "$src"/tee/driver/*; do tas+=("tee/driver/${f##*/}"); done

# Gatekeeper (stage 2, CE storage behind the PIN): TWRP 12.1 only speaks the HIDL
# android.hardware.gatekeeper@1.0, so HyOS990 scripts/gatekeeper_build.sh builds a HIDL 1.0 service
# over the LineageOS TEEGRIS gatekeeper backend (same "GATEKE" TA as the system, so the password
# handle enrolled by the system verifies). Its HIDL client library (android.hardware.gatekeeper@1.0.so)
# comes from the recovery itself; libgatekeeper.so from the LineageOS vendor (in libs above).
gk="$hyos/out/gatekeeper"
gk_files=(bin/hw/android.hardware.gatekeeper@1.0-service.teegris)
# TEEGRIS authenticates the client by its executable path: under its own name the TA refused the
# session (TEEC_ERROR_SECURITY, 29/11/2026), under the LineageOS one it opened. So the binary is
# installed as /vendor/bin/hw/android.hardware.gatekeeper-service.teegris.
gk_installed=bin/hw/android.hardware.gatekeeper-service.teegris

files=("${bins[@]}" "${libs[@]/#/lib64/}" "${tas[@]}")
for f in "${files[@]}"; do
    [[ -f $src/$f ]] || { echo "Error: missing $src/$f" >&2; exit 1; }
done
for f in "${gk_files[@]}"; do
    [[ -f $gk/$f ]] || { echo "Error: missing $gk/$f (bash scripts/gatekeeper_build.sh in HyOS990)" >&2; exit 1; }
done
rm -rf -- "$dst/bin" "$dst/lib64" "$dst/tee"
for f in "${files[@]}"; do
    install -D -m "$([[ $f == bin/* ]] && echo 0755 || echo 0644)" -- "$src/$f" "$dst/$f"
done
install -D -m 0755 -- "$gk/${gk_files[0]}" "$dst/$gk_installed"
all=("${files[@]}" "$gk_installed")
(cd "$dst" && sha256sum -- "${all[@]}") > "$dst/TEE-SHA256SUMS"
{ printf 'origin=HyOS990 out/extract/lineage/y2s/%s/fs/vendor (%s files)\n' "$build" "${#files[@]}"
  sed 's/^/gatekeeper: /' "$gk/origin.txt"; } > "$dst/TEE-ORIGIN"
printf 'Imported %s files from %s and the HIDL gatekeeper (%s bytes).\n' "${#files[@]}" "$build" "$(cd "$dst" && du -cb -- "${all[@]}" | tail -1 | cut -f1)"
