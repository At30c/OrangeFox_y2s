# Rules and record — OrangeFox_y2s

## Rules

1. Language: Brazilian Portuguese (pt-BR) is used **only** in the chat with the user. Code,
   identifiers, comments, program messages, file names, commit messages and documentation are
   written in English.
2. Document every change in the same delivery: this file (reason, files, checks, pending items)
   and the README when usage changes. Do not present planning as finished work.
3. This project is separate from HyOS990 so that the Android build system (repo, Python, Soong)
   stays out of HyOS990, whose no-Python rule still applies there. Our own scripts here are Bash.
4. Credit author, origin and license of everything that comes from third parties.
5. Never record passwords or personal data of the user.
6. Commit only when the user asks; messages end with
   `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
7. Never flash the device without the user's explicit request.

## Context

User decision (26/11/2026): replace the 2022 TWRP (`twrp_y2s-eng 11`, kernel 4.19.87) with an
OrangeFox built for HyOS990. Reasons: limited features, unreliable MTP, and `/data` formatted
without F2FS `project_quota`/`extra_attr` (that TWRP only adds them with
`external_storage.projid.enabled=1`, a property it does not set), which breaks the app-specific
storage directories on Android 17 (HyOS990 AGENTS, 26/11/2026). Choices: separate repository
`At30c/OrangeFox_y2s` (public), build on GitHub Actions, LineageOS kernel, both models.

## Record

### 26/11/2026 — Project created (not built yet)

- Device tree `device/samsung/y2s` from ExtremeXT's `android_device_samsung_x1s_TWRP`
  (`android-12.1`, `e71fec03e4eb`, Apache-2.0): `x1s` renamed to `y2s`.
- `recovery.fstab` rewritten for HyOS990: slot-a logical names (virtual A/B; checked on the device:
  `/dev/block/mapper/*_a`, `ro.boot.slot_suffix=_a`), `system_ext`, `mi_ext`, `system_dlkm` (ext4),
  `vendor_dlkm`; `/data` without `fileencryption`.
- `BoardConfig.mk`: prebuilt kernel per `FOX_VARIANT` (`prebuilt/y2s`, `prebuilt/y2slte`),
  `TW_DEVICE_VERSION=HyOS990`, brightness 0..486 (later corrected to 0..48600; LineageOS kernel: `BRT_SCALE` 1, because
  `CONFIG_PANEL_BACKLIGHT_PAC_3_0` is off), `TW_Y_OFFSET`/`TW_H_OFFSET` removed in favour of the
  OrangeFox status bar variables.
- `vendorsetup.sh`: OrangeFox variables (screen 2400, status bar 100, indents 48, clock left/right,
  no LED/flashlight, Samsung `SEANDROIDENFORCE`, MIUI features off, lptools).
- Checks done before choosing the kernel: both the LineageOS kernel and the HyOS990 system kernel
  (ExtremeKRNL) have `CONFIG_QUOTA` and `CONFIG_UNICODE`, so formatting `/data` with casefold and
  project quota does not break the system mount. In recovery, S-Boot passes `bootmode=2`, which
  the HyOS990 boot timer skips.
- `scripts/import_kernel.sh` copies `out/kernel/out-lineage/<variant>` from HyOS990 after
  checking its `SHA256SUMS`. `.github/workflows/build.yml` syncs fox_12.1 and builds both variants.

- Both kernels imported (y2slte Image `cec30627…9cdb`, y2s Image `14462c2b…752b`). The workflow
  builds y2slte first (the user's device) and skips a variant without an imported kernel.

- Repository `At30c/OrangeFox_y2s` created (public) and pushed. First run 45781259908 failed right
  after sourcing `build/envsetup.sh`: it is not written for the `bash -e` shell of GitHub Actions.
  The build step now loads it with `set +eu` and checks `lunch` and `mka` explicitly.
- Run 45782589023 reached the Soong analysis and stopped: `FOX_MAINTAINER_PATCH_VERSION` must be a
  whole number (`orangefox.mk:30`); set to 1. Run 45784126956 ran on the old commit (dispatched
  before the push landed).
- Run 45785438117 (commit `64ba186`) compiled the whole recovery in ~40 min and failed only on the
  size check: `recovery.img` 69,599,232 bytes > 68,939,776 (partition 69,009,408 minus the AVB
  footer). The LineageOS kernel is ~5.5 MB larger than the base tree's. `TW_EXTRA_LANGUAGES`
  (CJK fonts) dropped from `BoardConfig.mk`; pt_BR stays in the base language set.

- Run 45903263755 succeeded (both variants, artifacts in `out/run-45903263755/OrangeFox_y2s/`).
- Flashing it from TWRP failed: "image larger than the partition". The image was 69,009,424 bytes,
  16 more than the recovery partition (69,009,408, read on the device with `blockdev`):
  `FOX_USE_SAMSUNG_SPECIAL=1` appends `SEANDROIDENFORCE` after the AVB footer of an image already
  padded to the partition size (which also leaves the footer away from the end). Fix:
  `FOX_USE_SAMSUNG_SPECIAL=0` in `vendorsetup.sh` (not rebuilt yet). The artifacts were trimmed
  to 69,009,408 bytes in `out/run-45903263755/fixed/` (with `SHA256SUMS`); `avbroot avb verify`
  passes on them (hash descriptor and signature). The flashable ZIPs of that run were not changed.
- Installed on the device (OrangeFox boots). Brightness did not work: the panel driver of the
  LineageOS kernel reports `max_brightness` 48600 (x100 scale), so the earlier assumption of
  0..486 was wrong and the default 243 gave `actual_brightness` 3. Writing 24300 live was accepted
  (`actual_brightness` 403). `BoardConfig.mk` now uses `TW_MAX_BRIGHTNESS` 48600 and default
  24300 (not rebuilt yet).
- Commit `3f1f451` (size and brightness) pushed; run 45922573748 dispatched, then cancelled to
  include the fix below.
- MTP: the server started before the cable was plugged in, failed with ESHUTDOWN on the bulk
  endpoint and never retried (Mount > MTP off/on restarts it). After the restart the host opens
  the session and lists the storage, but listing objects hangs: the server waits on the bulk-out
  endpoint for a command that never arrives, also with `sys.usb.ffs.aio_compat=true` set live.
  Suspect: the dwc3/FunctionFS path of the LineageOS kernel. Not fixed; adb push/pull works.
- Logical partitions were never mapped by the recovery ("unable to update logical partition" for
  all of them, then "Unable to find partition for path '/system_root'" and "* No ROM"): without
  `AB_OTA_UPDATER`, `Prepare_Super_Volume` builds the name from the mount point ("vendor") and
  ignores the `vendor_a` written in the fstab. Our own patch
  `patches/bootable_recovery/0001-map-logical-partitions-by-fstab-name.patch` (against
  `fox_12.1` `partitionmanager.cpp`, checked with `patch --dry-run`) keeps a bare fstab name per
  mount point, also in `Unmap_Super_Devices`; the workflow applies the series after the sync.
  Making the recovery A/B instead was rejected: boot/recovery are not slotted on this device.
  Not compiled locally (no Android tree here). A ZIP install itself was unaffected (the updater
  maps `*_a` through libfs_mgr): `HyOS990_y2slte_20261126.zip` installed successfully.
- Run 45924677388 (commit `ce8c407`) succeeded: patch applied ("patching file
  partitionmanager.cpp"), images 69,009,408 bytes, `avbroot avb verify` passes; y2slte image
  `bc0860b0…3cb9`. Not booted on the device yet.
- Recovery loop on the splash (user report, 26/11/2026), with this image and also with the trimmed
  run-45903263755 image that had booted before: the HyOS990 CACHE log collector (LineageOS kernel)
  recorded `Service 'recovery' received signal 11` every ~5 s, right after reading
  `/data/media/0/.foxs`. That settings file had been saved after changing language (`pt_BR`), time
  zone (`GRNLNDST3GRNLNDDT`) and status bar/clock styles; which value crashes the recovery is not
  known. S-Boot keeps forcing recovery until one boots, so the old TWRP (dump of the device's
  recovery) was flashed with Heimdall (user request) to get out; MISC's first 4 KiB were also
  zeroed (user request; not the cause). From TWRP, `.foxs` → `.foxs.bak` and `Fox/.theme` →
  `.theme.bak` (copies and logs in HyOS990 `out/logs/orangefox-loop-20261126/`). Pending: flash
  this image again and change one setting at a time to find the crashing value.

- Tap to wake (user request, 27/11/2026): `TW_NO_SCREEN_BLANK := true`. OrangeFox blanked with
  `gr_fb_blank(true)` (gui/blanktimer.cpp), which powers the panel down and makes the Samsung
  `sec_ts` touch controller suspend, so a touch could not wake the screen. With the flag the
  screen only goes to brightness 0 and the blank timer unblanks on the next touch, as the old
  TWRP did. Cost: the panel stays powered (black) while blanked. Not built yet.
- That build (run 45958898063) started with the screen off: with `TW_NO_SCREEN_BLANK` the minui
  `fbdev_blank` (minuitwrp/graphics_fbdev.cpp) only writes the brightness (truncated to 3 chars)
  and never issues `FBIOBLANK`, so the start-up blank/unblank never powers the panel on. Writing
  `0` to `/sys/class/graphics/fb0/blank` live turned the screen on (user confirmed). The recovery
  init now does that write `on init`.

- Run 46079219990 (commit `c658a4e`) succeeded; y2slte image `8d8da90b…957b` (69,009,408
  bytes, `avbroot avb verify` passes, the ramdisk `init.recovery.exynos990.rc` has the `fb0`
  unblank). Flashed on 27/11/2026 from the running system (root `dd`, user request "atualize o
  OrangeFox"), read-back hash identical; the previous recovery (`eb1115ec…101a`) was saved in
  HyOS990 `out/flash/y2slte/recovery-backup-20261127T2055.img`.
- Device test of that image (27/11/2026, user): the screen comes up, brightness works and touch
  wakes the screen; while blanked it is only dimmed (TW_NO_SCREEN_BLANK), which the user accepted.
  adb works in recovery. Still to test: MTP, mounting the `_a` partitions from the UI, Format Data.

- Decryption, stage 1 (user request, 29/11/2026: "já adiantaria se corrigisse o OrangeFox pra
  aceitar a criptográfica"; stage chosen: metadata only). HyOS990 on the LineageOS vendor base
  now keeps the official FBE v2 + metadata encryption (virtual A/B needs `/data` on
  device-mapper), so this recovery has to unlock it. Not built or tested yet.
  - Header: `--os_version 17.0.0` and `PLATFORM_SECURITY_PATCH` 2026-11-01, as the HyOS990
    boot header (copied from the pinned LineageOS boot.img; read on the device). The old
    14.0.0/2099-12 would make the TEEGRIS keymaster refuse or upgrade the vold keys, and an
    upgraded key no longer opens `/data` in the system. `VENDOR_SECURITY_PATCH` 2025-07-01 (the
    LineageOS vendor value).
  - `TW_INCLUDE_CRYPTO`, `TW_INCLUDE_CRYPTO_FBE`, `TW_INCLUDE_FBE_METADATA_DECRYPT`,
    `TW_USE_FSCRYPT_POLICY := 2`, `BOARD_USES_METADATA_PARTITION`; `recovery.fstab` `/data` with
    the LineageOS flags (`inlinecrypt`, `fileencryption=aes-256-xts:aes-256-cts:v2+inlinecrypt_optimized`,
    `metadata_encryption=aes-256-xts`, `keydirectory=/metadata/vold/metadata_encryption`,
    `formattable`); `vendor.prop` with the three `ro.crypto.*` values of the device.
  - New `scripts/import_tee.sh` copies 38 Samsung blobs (9,409,869 bytes) unchanged from the
    LineageOS 24.0 y2s vendor extracted by HyOS990 (`lineage-24.0-20261121-nightly-y2s-signed`)
    to `recovery/root/vendor/`: `tzdaemon`, `tzts_daemon`, the keymaster 4.0 service, its 24
    vendor libraries and the TEEGRIS root, SKM, KEYMST, STIMER and driver TAs, with
    `TEE-SHA256SUMS` and `TEE-ORIGIN`. Gatekeeper left out: the LineageOS one is AIDL and binds
    `AIBinder_Class_setTransactionCodeToFunctionNameMap@LIBBINDER_NDK36`, missing from this
    recovery's libbinder_ndk (Android 12.1), and TWRP 12.1 only speaks HIDL gatekeeper; so CE
    storage behind a PIN (`/sdcard`) is not expected to open in this stage. The other
    undefined symbols of the set are weak or in the recovery libc/liblog/libbinder_ndk (checked
    with readelf against the run-46079219990 ramdisk).
  - Size: the ramdisk of run 46079219990 is 21,475,385 bytes gzip; the same cpio is 13,036,568
    bytes with `xz --check=crc32 --lzma2=dict=32MiB` (TWRP 12.1 `BOARD_RAMDISK_USE_XZ`, kernel
    has `CONFIG_RD_XZ`); the image had 3.1 MB free before.
  - `init.recovery.exynos990.rc`: mounts `efs` (tzdaemon keeps `/mnt/vendor/efs/tee/srt`), creates
    the TEE sockets and directories, starts `tz_service` on post-fs and, on
    `vendor.tzdaemon=Ready`, sets `vendor.TEEGRIS.loaded`, writes `/proc/iccc_ready` and starts
    tzts and the keymaster (property triggers instead of the vendor `wait_for_prop`, which would
    stall the init queue if the TEE failed). The services run with `LD_LIBRARY_PATH=/vendor/lib64`
    (the LineageOS vendor carries its own libc++/libbase/libhidlbase; the recovery linker only
    searches `/system`) and `seclabel u:r:recovery:s0`. The recovery VINTF manifest declares the
    keymaster 4.0 HIDL instance.
  - Risks: a keymaster that never registers may keep TWRP waiting at start-up; the recovery
    backup and Heimdall/Download mode stay as the way back. On an unencrypted `/data` (Samsung
    vendor base) the new fstab flags have not been tried.


- Faster builds (user request, 29/11/2026: "pode implementar as três"). Run 46079219990 spent
  3.5 min in the sync and 44 min in `mka recoveryimage` for both variants.
  - Workflow: a `variant` input (`y2slte` default, `y2s`, `both`; a tag build keeps both) and
    ccache (`USE_CCACHE`, `CCACHE_EXEC=/usr/bin/ccache`, 8 GB, compressed) kept between runs with
    `actions/cache/restore`/`save` (one key per run, restored from the newest; saved even when the
    build fails); `ccache -s` is printed after the build. YAML checked; not run yet.
  - New `scripts/repack_ramdisk.sh y2s|y2slte [--base IMAGE] [--output IMAGE] [--compress
    keep|xz|gzip|lz4]`: local rebuild for ramdisk-only changes (rc, `recovery.fstab`, `vendor.prop`,
    files under `recovery/root`), without an Android tree. It unpacks the newest CI image (or
    `--base`) with HyOS990 `scripts/bootimg.sh`, appends to the cpio only the staged files that
    differ from the base plus missing directories (GNU `cpio -A -H newc -R 0:0`, no root; the
    kernel unpacker lets the later entry win), merges the `vendor.prop` values into
    `prop.default`, recompresses as the base (or `--compress`), repacks with the same header,
    kernel, dtb and recovery dtbo, and redoes the AVB hash footer with avbroot and the AOSP
    `testkey_rsa4096` that HyOS990 already keeps (`out/tools/avb/keys/6a224754880a57ab.pem`, same
    key as the CI build). It refuses a base whose header differs from the `--os_version` and
    `PLATFORM_SECURITY_PATCH` of `BoardConfig.mk` (keymaster key binding). Changes to TWRP flags
    or sources still need the CI. Running the prebuilt `magiskboot` of the OrangeFox vendor repo
    was not used (blocked by the session permissions).
  - Checks: syntax; the old run-46079219990 image is refused (14.0.0/2099-12); on a scratch copy
    with the header set to 17.0.0/2026-11 (test only), `keep` stopped at the partition size
    (gzip: the TEE blobs do not fit), `--compress xz` gave a 15,302,876-byte ramdisk and a
    69,009,408-byte image that `avbroot avb verify` accepts; kernel, dtb and recovery dtbo equal
    to the base; unpacking gives the new rc, fstab, props and TEE files (49 appended entries).


Pending: test on the
device (boot, touch, brightness, MTP, adb, mounting the `_a` partitions, Format Data features with
`dump.f2fs`), and calibrate `OF_STATUS_H` to the camera hole.
