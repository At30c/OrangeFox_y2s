# OrangeFox for the Galaxy S20+ (y2s / y2slte) — HyOS990

OrangeFox Recovery (`fox_12.1`) for the Samsung Galaxy S20+ 5G (SM-G986B, `y2s`) and LTE
(SM-G985F, `y2slte`), made for the [HyOS990](https://github.com/At30c) HyperOS port. It replaces
the 2022 TWRP (`twrp_y2s-eng 11`), which formats `/data` without the F2FS project quota that
Android 17 needs and has an unreliable MTP.

## What is different from a stock S20 recovery

- **Kernel:** the LineageOS 24.0 kernel (`android_kernel_samsung_universal9830`) built by HyOS990
  (`scripts/lineage_kernel.sh`), with quota, casefold (`CONFIG_UNICODE`), F2FS compression, EROFS,
  FunctionFS (adb/MTP) and the HyOS990 series. One prebuilt set per model in
  `device/samsung/y2s/prebuilt/<variant>/` (`Image`, `dtb.img`, `dtbo.img`, `origin.txt`).
- **Format Data:** `emulated_storage.mk` sets `external_storage.projid.enabled` and
  `external_storage.casefold.enabled`, so `/data` is formatted with `project_quota,extra_attr`
  and casefold. Without the project quota, vold cannot set the project id of the app-specific
  directories (`Android/data/<package>`) and apps such as the Theme Manager fail with `EACCES`.
- **Partitions:** HyOS990 virtual A/B on `super`: the fstab uses the slot-a logical names
  (`system_a`, `system_ext_a`, `vendor_a`, `product_a`, `odm_a`, `mi_ext_a`, `system_dlkm_a`,
  `vendor_dlkm_a`), EROFS or ext4. `/data` uses the LineageOS FBE v2 + metadata encryption of HyOS990 on the LineageOS vendor base (since 29/11/2026); the recovery runs the TEEGRIS keymaster and a HIDL gatekeeper built from the LineageOS backend for it (`scripts/import_tee.sh`), so metadata, DE and the PIN-protected CE storage (`/sdcard`) open.
- **Brightness:** 0..486 (the LineageOS kernel has no x100 brightness scale).

## Building

The build runs on GitHub Actions (`.github/workflows/build.yml`, manual run or a `v*` tag): it syncs
OrangeFox with the official sync script (`./orangefox_sync.sh --branch 12.1`), copies the device tree
and builds `recoveryimage` for the `variant` input of the manual run (`y2slte` by default, `y2s`
or `both`; a tag builds both). ccache is kept between runs (actions/cache). The artifact (and the
release, for a tag) holds `OrangeFox_<variant>_recovery.img`, the OrangeFox ZIPs and `SHA256SUMS`.

Ramdisk-only changes (rc files, `recovery.fstab`, `vendor.prop`, files under `recovery/root`) can be
rebuilt locally in seconds from the newest CI image in `out/run-<id>/`, using HyOS990
`scripts/bootimg.sh` and avbroot (`../HyOS990`, or `HYOS990_DIR`):

```sh
scripts/repack_ramdisk.sh y2slte            # out/repack/y2slte-<UTC>/OrangeFox_y2slte_recovery.img
scripts/repack_ramdisk.sh y2slte --base IMAGE --output OUT.img
```

It refuses a base whose header (os_version, patch level) differs from `BoardConfig.mk`. Changes to
`BoardConfig.mk` flags or to the recovery sources still need the CI build.

Updating the TEEGRIS/keymaster blobs from the HyOS990 LineageOS vendor: `scripts/import_tee.sh`.

Updating the prebuilt kernel after a HyOS990 kernel build:

```sh
scripts/import_kernel.sh y2s      # from ../HyOS990/out/kernel/out-lineage/y2s
scripts/import_kernel.sh y2slte
```

Local build (same steps as the workflow):

```sh
git clone https://gitlab.com/OrangeFox/sync.git && cd sync
./orangefox_sync.sh --branch 12.1 --path ~/fox_12.1
cp -r device/samsung/y2s ~/fox_12.1/device/samsung/y2s
cd ~/fox_12.1 && export FOX_VARIANT=y2slte && source build/envsetup.sh
lunch twrp_y2s-eng && mka adbd recoveryimage
```

## Installing

Flash the image of your model to the `RECOVERY` partition (Heimdall/Odin, or `dd` from a root
shell). The bootloader must be unlocked and `vbmeta` must have verification disabled (HyOS990
already flashes it with flags 3).

## Credits and licenses

- Device tree base: [ExtremeXT/android_device_samsung_x1s_TWRP](https://github.com/ExtremeXT/android_device_samsung_x1s_TWRP)
  (branch `android-12.1`, commit `e71fec03e4eb`), Copyright (C) 2024 The Android Open Source Project
  and The TWRP Open Source Project, Apache-2.0. The recovery firmware blobs in
  `recovery/root/vendor/firmware` come from the same tree (Samsung).
- OrangeFox Recovery Project: <https://gitlab.com/OrangeFox>.
- Kernel: LineageOS (`android_kernel_samsung_universal9830`, GPL-2.0) with the HyOS990 series.
- This repository: Apache-2.0 (`LICENSE`).

## State

Not built or tested yet. See `AGENTS.md` for the record and the pending items.

## A/B slots and fastbootd (22/12/2026)

The recovery reads the HyOS990 slot table in `misc` and mounts the partitions of the confirmed slot (`system_a` or
`system_b`...). From the OrangeFox terminal or adb: `hyos_slot` (both slots, next boot, slot in use), `hyos_slot set-active
_a|_b`, `hyos_slot unbootable _a|_b`. fastbootd (`adb reboot fastboot`) has the AOSP boot control HAL, so `fastboot getvar
current-slot`, `fastboot set_active a|b` and flashing logical partitions use the same slots.
