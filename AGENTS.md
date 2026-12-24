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


- Device test of decryption stage 1 (29/11/2026, user: "se tudo tiver certo com o OrangeFox,
  instale para testarmos"). Run 46262421599 (commit `23480e0`): y2slte image `83f59ec3…0709`,
  header 17.0.0/2026-11, xz ramdisk 17,573,180 bytes, `avbroot avb verify` OK, TEE blobs equal to
  `TEE-SHA256SUMS`. Previous recovery saved in HyOS990
  `out/flash/y2slte/recovery-backup-20261129T1043.img` (`8d8da90b…`, run 46079219990); written with
  root `dd` from the system, read back equal.
  - Boot 1: TEE Ready, keymaster and keystore2 up, but "Unable to decrypt metadata encryption".
    Two causes: the keymaster only registered ~10 s later (it waits for the StrongBox instance,
    "StrongBox keymaster is not registered yet, 61 th try"), and libfs_mgr refused the default
    fstab, which TWRP takes from the system vendor (`/vendor/etc/fstab.exynos990`, also copied
    to `/etc/additional.fstab`): its logical partitions are `slotselect` and the recovery had no
    slot suffix ("Error updating for slotselect").
  - Fixes, all ramdisk-only and built with `scripts/repack_ramdisk.sh` (no CI): the StrongBox
    service and its "SBXPXY" TA (`import_tee.sh`, 40 files), its VINTF instance and rc service;
    `system/bin/hyos_slot_suffix.sh`, run by `exec` on `fs`, reads the active slot from misc
    (offset 2048: suffix plus the "BCAB" magic written by the HyOS990 LineageOS kernel, patch
    0001) and sets `ro.boot.slot_suffix`, which `fs_mgr_get_boot_config()` checks before the
    kernel command line (S-Boot does not pass the recovery header command line:
    `buildvariant=eng` is missing from `/proc/cmdline`). An `additional.fstab` tried on the way
    was dropped: TWRP overwrites that file at start-up with its copy of the vendor fstab.
  - Boot 2 (first repack) showed only the Samsung splash and unstable adb: the repack kept the
    working-tree mode of `init.recovery.exynos990.rc` (0775) and init skips group-writable rc
    files, so the whole device rc (fb0 unblank, `sys.usb.configfs`, TEE) never ran.
    `repack_ramdisk.sh` now sets 0755/0644 on the staged files.
  - Boot 3 (image `22d9277e…0356`): `ro.boot.slot_suffix=_a`, shared secret negotiation
    concluded, "Successfully decrypted metadata encrypted data partition with new block device:
    '/dev/block/dm-8'", system DE key installed. CE storage then failed as expected ("Unable to
    decrypt FBE device", decrypt helper signal 6; the device has a PIN and there is no
    gatekeeper yet), so `/sdcard` stays locked.
  - Key safety check: rebooting to the system afterwards gave `ro.crypto.state=encrypted`,
    `/data` on dm-48 and boot completed; the recovery did not upgrade or break the vold keys.
    After the user unlocked with the PIN, `/data/media/0` showed its real names (CE key intact;
    user: "parece que o sistema está bem, conseguiu desbloquear").
  - Pending: stage 2 (gatekeeper and the PIN/synthetic password for CE); Format Data on an
    encrypted device; these ramdisk fixes are not in a CI build yet.


- Decryption stage 2 (user: "Vamos para o orangefox ver a questão da criptográfia", "use o que for
  da Lineage para não dar conflito com nada"): **CE storage behind the PIN now opens** (29/11/2026;
  `/sdcard` listed DCIM, Download, MIUI; the system booted afterwards with `/data` encrypted).
  - Gatekeeper: TWRP 12.1 only calls the HIDL `android.hardware.gatekeeper@1.0`; the LineageOS one
    is AIDL. HyOS990 `scripts/gatekeeper_build.sh` builds a HIDL 1.0 service
    (`modules/exynos990/gatekeeper_hidl/Gatekeeper.cpp`) over the unchanged LineageOS TEEGRIS
    backend (`TeegrisGateKeeper.cpp`, same "GATEKE" TA as the system). `import_tee.sh` installs it
    (with the LineageOS `libgatekeeper.so` and the GATEKE TA); a Samsung stock HIDL gatekeeper was
    tried first and dropped at the user's request. The rc starts it on `vendor.tzts_daemon=Ready`
    and the VINTF manifest declares it.
  - Found on the device, in order:
    1. TEEGRIS authenticates the client by its executable path: under its own name the TA refused
       the session (TEEC_ERROR_SECURITY), so it is installed as
       `/vendor/bin/hw/android.hardware.gatekeeper-service.teegris` (the LineageOS path). With the
       wrong name the boot-time session failure also broke the metadata decryption once.
    2. Started right after tzdaemon the session also failed; started after tzts it opens.
    3. TWRP took the FDE path (`cryptfs_check_passwd`, SIGABRT) because the DE key setup failed:
       the TWRP vold (`KeyUtil.cpp installProvisioningKey`) needs the "fscrypt" session keyring,
       which Android init creates but the recovery init does not ("Unable to find device
       keyring"). New `device/samsung/y2s/src/fscrypt_keyring/fscrypt_keyring.c` (NDK r25c of
       HyOS990, `recovery/root/system/bin/hyos_fscrypt_keyring`) creates it; the rc runs it by
       `exec` on `fs`. After that the DE keys installed and the PIN prompt went the FBE way.
    4. The gatekeeper aborted in `copy_buffer_to_shared() bad parameters`: libteecl (disassembled)
       checks memref offset + size against the shared memory, and `TeegrisGateKeeper` leaves the
       offset words of its `sized_buffer` members uninitialized (zero on LineageOS by luck, stack
       garbage in our build). The HIDL service now keeps the object in static storage
       (zero-initialized); the LineageOS source stays unchanged.
  - Key safety: TWRP works on copies of the key blobs in `/tmp` ("Upgrading key" acts on the
    copy); the system booted and decrypted normally after each recovery test.
  - Recovery image `4de02d99…49fb1` (repack of run 46262421599), written to the device and kept in
    HyOS990 `out/flash/y2slte/OrangeFox_y2slte_recovery-decrypt-20261129.img`. Not in a CI build or
    a commit yet. `.milock` (Xiaomi) did not get in the way.


- Repack AVB key (29/11/2026): `scripts/repack_ramdisk.sh` takes the key from HyOS990
  `scripts/avb.sh key`/`pubkey`, i.e. the private release key `HYOS_KEYS_DIR/avb.pem` when present
  (checked: a repacked y2slte image carries the new public key and verifies). The CI build keeps the
  public AOSP testkey_rsa4096 (no secrets in a public CI); recovery AVB is not enforced while the
  vbmeta keeps verification disabled.

Pending: test on the
device (boot, touch, brightness, MTP, adb, mounting the `_a` partitions, Format Data features with
`dump.f2fs`), and calibrate `OF_STATUS_H` to the camera hole.

- Slot suffix cleared after start-up (29/11/2026): `ro.boot.slot_suffix`, set on `fs` for the
  metadata decryption, made the AOSP updater of ROM packages append it to names that already
  carry `_a` (HyOS990 0.2.0 install created `system_a_a` and bootlooped). `hyos_slot_suffix.sh
  clear`, run by `init.recovery.exynos990.rc` on `property:orangefox.postinit.status=1`, deletes
  it with `/system/bin/resetprop`. HyOS990 `package.sh` also refuses an A/B install while the
  property is set (`E1002`). Repack `7b36489b…37079` (base run 46262421599), copied to HyOS990
  `out/flash/y2slte/OrangeFox_y2slte_recovery-slotfix-20261129.img`; not flashed or tested yet
  (to check: decryption still done before the trigger, PIN decryption, empty property).
  Flashed and tested on 29/11/2026 (user request): the trigger ran at 21.56 s, after start-up,
  and exited 0 in 12 ms (the following "Sending signal 9" is init's normal process group cleanup
  of an `exec`); metadata decryption (`dm-8`) and user 0 FBE decryption had already succeeded;
  `ro.boot.slot_suffix` empty afterwards, `/sdcard` readable. PIN decryption not retested (the
  freshly formatted data has no PIN yet).

- USB link dropping and charging stopping in the recovery (30/11/2026, user report, HyOS990 beta
  test). The kernel log (`dmesg` saved to `/cache` from the OrangeFox terminal) showed 998 gadget
  rebinds in 24 s after boot: the recovery `init.rc` (`sys.usb.config=adb && sys.usb.ffs.ready=1`)
  and `init.recovery.usb.rc` (same trigger) both configured the adb gadget, and the device action
  removed `f1`/`f2` and re-bound the UDC, so adbd rewrote its descriptors, set
  `sys.usb.ffs.ready=1` again and both actions ran again. The host never saw a stable device and
  the Samsung battery driver put the port in USB suspend ("slate mode on or set usb suspend"), so
  charging stopped as well; unplugging broke the loop. The duplicate adb action was removed from
  `init.recovery.usb.rc` (the mtp/mass storage combinations keep theirs, the recovery init.rc has
  none). Repack `c8676c3b…037e` (base CI run 46321837046) written to the device: 1 bind per boot,
  link stable. Committed in `a9058cb` (30/11) and built by CI run 46555684244 (the recovery of
  the HyOS990 beta tar, SHA-256 `1d9ad125…e553`).
- Metadata decryption fails on the HyOS990 0.2.2 data (same day): the TEEGRIS keymaster refuses the
  key, `km_check_key_os_version_patchlevels: key_os_patchlevel(204800) > _os_patchlevel(202611)`;
  the system upgraded the key blob with OS patch level 2048-00 at some boot after 29/11, while the
  recovery header says 2026-11, so TWRP falls back to FDE and every PIN is "wrong". Source of the
  2048 value not found yet. Logs in HyOS990 `out/diagnostics/orangefox-pin-20261130/`.
- Cause of the 2048-00 patch level and fix (30/11/2026, user: "vamos atrás de ver o porque que o
  patch foi pra 2048"). The system keymaster attestation certificates (keystore2 DB) carry
  osVersion 170000, osPatchLevel 204800 and vendorPatchLevel 20480001, although the system and
  vendor props (2026-10-01, 2025-07-01) and the AVB properties are normal and
  `libkeymaster_helper.so` parses them correctly. The difference is the ICCC TA
  (`00000000-0000-0000-0000-0053545354ab`, "\0STST\xab"): the system loads it and the keymaster takes
  its root of trust from it; the recovery did not ship it, logged "Can't get root of trust info" and
  used the recovery `ro.build.version.security_patch` (202611) as the current level, below the key's.
  With the TA the recovery keymaster logs `ICCC os_patchlevel/boot_patchlevel/vendor_patchlevel :
  4294935296` (0xffff8300; its low 11 bits, 0x300, decode as 2048-00 in the boot header format), the
  same value the system uses, presumably left by S-Boot on this unlocked device (not confirmed).
  `scripts/import_tee.sh` now imports that TA. Repack `08269924…5023` (with the USB fix) written to the
  device: metadata decrypted (`dm-8`), the user's PIN accepted ("User 0 Decrypted Successfully"),
  `/sdcard` listed. Committed in `a9058cb` (30/11) and built by CI run 46555684244.
- MTP listing/transfer hang (30/11/2026, tester report: copy stuck at 0% after Format Data). The
  system MTP works over the same ffs.mtp function (20 MB in about 1 s), so the kernel path is fine.
  In the recovery, a dwc3 trace showed every request completing (the 338-byte property list and
  the response sent) and the device then waiting for the next command; a libmtp probe on the host
  (libmtp debug) crashed with SIGSEGV in strlen inside `LIBMTP_Open_Raw_Device`, right after
  "Unpacking MTP OPL, size 326 (prop_count 24)". Cause in `mtp/ffs`: `MtpStorage::getObjectPropertyList`
  wrote DateModified, DateAdded and OriginalReleaseDate as uint64 (as `node.cpp` stores them), while
  MTP defines them as DateTime strings and libmtp dereferences the value as a string; `node.cpp` also
  added artist, album name, duration and description twice. New patch
  `patches/bootable_recovery/0002-mtp-send-dates-as-strings-and-drop-duplicate-properties.patch`
  (dry run clean against fox_12.1), on branch `mtp-fix` (on `main` as `c6f800d`), CI run 46555684244.
  Built by CI run 46555684244 (`14e1ebd3…6837`, branch `mtp-fix`, also carrying the USB and ICCC
  fixes) and written to the device: gvfs lists `Internal Storage`, 300 MB copied to the phone in
  17 s and back in 15 s with matching SHA-256 on host, phone and copy. Merged into `main`.

## 19/12/2026 — First y2s (S20+ 5G) image requested; MTP patch reduced

- The owner asked for the y2s variant (HyOS990 now builds one ROM for the S20+ LTE and 5G; each model keeps its own
  recovery, because the image carries the DTBO of the model and Download mode cannot choose).
- Run 50568500767 stopped at "Apply the HyOS990 recovery patches": upstream fox_12.1 has the MTP date fix since
  11/12/2026 (331f5dae, POQDavid), the same change as the `MtpStorage.cpp` part of `0002`. That part was removed; the
  patches apply to 8d3349a9 (checked locally). Not tested on an SM-G986B.

## 22/12/2026 — fastbootd with the A/B slots; the recovery follows the slot table

- Owner's request, after the same change passed on the M21s (OrangeFox_f41 `2a258e0`, `1f7eb18`). Before, fastbootd had no boot
  control HAL: empty `current-slot` (06/12/2026) and metadata slot 0 only (HyOS990 docs/wifi-display.md, 14/12/2026).
- `device.mk`: the AOSP default HIDL boot control HAL for the recovery (`android.hardware.boot@1.2-impl.recovery`,
  libboot_control: the misc table of the HyOS990 kernel), loaded passthrough in fastbootd and declared in
  `vendor/etc/vintf/manifest.xml` with `arch="64"` (without it the whole manifest fails to parse and the keymaster cannot
  register: found on the M21s). The workflow refuses a passthrough HAL without `arch`. TWRP itself only calls a boot HAL with
  `AB_OTA_UPDATER`, not set here.
- `src/hyos_slot/hyos_slot.c` and `system/bin/hyos_slot` (same source and binary as OrangeFox_f41, `bccf9f40…`, built by the new
  `scripts/build_helpers.sh` with the HyOS990 NDK; `hyos_fscrypt_keyring` rebuilt identical): status, `set-active`,
  `unbootable` from the recovery terminal.
- `hyos_slot_suffix.sh` (OrangeFox_f41 version): the slot comes from `hyos_slot recovery-slot` (the last booted slot when
  confirmed, else the confirmed one) instead of the bare suffix field, `recovery.fstab` is rewritten to `_b` when that slot is
  used (it had the `_a` names fixed), the suffix stays in fastboot mode, and an rc action on `sys.usb.config=fastboot` sets it
  again and restarts fastbootd.
- Not built or tested on the S20+ yet.

## 24/12/2026 — Kernel of HyOS990 0.4.3 in both variants; rebuild requested

- Owner's request: rebuild the S20+ recovery with the new fixes. The fastbootd A/B change of 22/12 was built by run 51046895328
  (both checks passed) but never flashed; the image in the owner's download folder is still the 20/12 build.
- The prebuilt kernels were the HyOS990 LineageOS kernel of 25-26/11 (`97369af`, series `10f948f5…`). Now both carry the
  kernel of HyOS990 0.3.3-0.4.3 (`1a781d0`, series `bd68bd76…`, build #36 of 22/12, Image `7d965196…`), the one the ROM boots.
  dtb.img and both DTBOs are unchanged (same hashes as before).
- `scripts/import_kernel.sh`: HyOS990 builds one Image for both S20+ models and its y2slte output carries the y2s DTBO
  (`dtbo-y2s.img`); `out-lineage/y2s` is no longer built (it still held the 26/11 kernel). The y2s variant now takes Image and
  dtb.img from the y2slte output and its `dtbo-y2s.img` as dtbo.img (origin.txt says so). The prebuilt SHA256SUMS is written
  for the three copied files, so the y2slte one no longer lists `dtbo-y2s.img`.
- Run 51673341619 (both variants, 35 min): `OrangeFox_y2slte_recovery.img` `374ff3fd…`, `OrangeFox_y2s_recovery.img` `d51217c6…`;
  the kernel extracted from both boot images is `7d965196…`. The Odin tars (`787a9117…` y2slte, `f4cfc37c…` y2s) are the
  previous ones with only `recovery.img` replaced (built in HyOS990 `out/orangefox/run-51673341619/odin`).
- **Tested on the owner's S20+ LTE** (SM-G985F, HyOS990 0.4.3), written with root `dd` and read back: kernel #36 in the
  recovery, `hyos_slot status` reads the slot table, `ro.boot.slot_suffix` cleared ~24 s after start-up, adb stable (one
  adb to mtp,adb switch at start-up), fastbootd answers `current-slot a`, `slot-count 2`, `slot-successful:a yes`,
  `slot-unbootable:b yes` (this closes the 22/12 change), PIN decryption ("Data successfully decrypted", CE readable),
  and the system booted and unlocked afterwards. The y2s variant is untested on a phone.
