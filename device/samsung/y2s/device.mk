#
# Copyright (C) 2024 The Android Open Source Project
# Copyright (C) 2024 The TWRP Open Source Project
#
# SPDX-License-Identifier: Apache-2.0
#

# Enable project quotas and casefolding for emulated storage without sdcardfs
$(call inherit-product, $(SRC_TARGET_DIR)/product/emulated_storage.mk)

# VNDK
PRODUCT_TARGET_VNDK_VERSION := 30

# API
PRODUCT_SHIPPING_API_LEVEL := 29

# Dynamic partitions
PRODUCT_USE_DYNAMIC_PARTITIONS := true

# fastbootd. Without a boot control HAL it reported no slots and read metadata slot 0 (HyOS990
# docs/wifi-display.md, 14/12/2026). The AOSP default HIDL boot control HAL (hardware/interfaces boot
# 1.2, libboot_control: the bootloader_control at offset 2048 of misc, the table the HyOS990 kernel
# reads) is loaded passthrough inside fastbootd; it takes the current slot from ro.boot.slot_suffix
# (system/bin/hyos_slot_suffix.sh). TWRP itself only calls a boot HAL with AB_OTA_UPDATER, which this
# device does not set. Same as OrangeFox_f41, tested there on 22/12/2026.
PRODUCT_PACKAGES += \
    android.hardware.boot@1.2-impl.recovery \
    android.hardware.fastboot@1.0-impl-mock \
    fastbootd

# Screen
TARGET_SCREEN_WIDTH := 1440
TARGET_SCREEN_HEIGHT := 3200
