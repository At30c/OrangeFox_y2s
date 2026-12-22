#!/usr/bin/env bash
# Builds the two small helpers the recovery runs at start-up into
# device/samsung/y2s/recovery/root/system/bin/, with the NDK r25c that HyOS990 installs
# (bash scripts/dependencies.sh install audio there):
#   hyos_slot            (src/hyos_slot): the HyOS990 A/B slot table in misc;
#   hyos_fscrypt_keyring (src/fscrypt_keyring): the "fscrypt" keyring the TWRP vold needs.
# By At30c, Apache-2.0.
#
# Usage: scripts/build_helpers.sh [HYOS990_DIR]
set -Eeuo pipefail
root=$(cd -- "${BASH_SOURCE[0]%/*}/.." && pwd)
hyos=$(cd -- "${1:-$root/../HyOS990}" && pwd)
dev="$root/device/samsung/y2s"
out="$dev/recovery/root/system/bin"
# shellcheck disable=SC1091
source "$hyos/scripts/dependencies.sh" >/dev/null
tc="$HYOS_AUDIO_NDK_DIR/toolchains/llvm/prebuilt/linux-x86_64/bin"
[[ -x $tc/aarch64-linux-android30-clang ]] || {
    echo "Error: NDK missing: $HYOS_AUDIO_NDK_DIR (bash scripts/dependencies.sh install audio in HyOS990)" >&2
    exit 1
}
build() {
    "$tc/aarch64-linux-android30-clang" -O2 -Wall -Wextra -Werror -o "$out/$1" "$2"
    "$tc/llvm-strip" "$out/$1"
    chmod 0755 "$out/$1"
}
mkdir -p -- "$out"
build hyos_slot "$dev/src/hyos_slot/hyos_slot.c"
build hyos_fscrypt_keyring "$dev/src/fscrypt_keyring/fscrypt_keyring.c"
(cd "$out" && sha256sum hyos_slot hyos_fscrypt_keyring)
