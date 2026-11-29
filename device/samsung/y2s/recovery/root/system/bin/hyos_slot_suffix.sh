#!/system/bin/sh
# HyOS990: the vendor fstab of the system marks its logical partitions slotselect, and the
# metadata decryption reads that fstab; without a slot suffix libfs_mgr refuses it ("Error
# updating for slotselect"). fs_mgr_get_boot_config() checks ro.boot.slot_suffix before the
# kernel command line, and S-Boot does not pass the boot image command line, so the suffix is
# set here from misc: offset 2048 holds the bootloader_control of the HyOS990 kernel (LineageOS
# patch 0001), whose first two bytes are the active slot suffix and bytes 4..7 the "BCAB" magic.
# Only read; the kernel keeps the slot logic. Falls back to _a. By At30c, Apache-2.0.
#
# "clear" (init.recovery.exynos990.rc, once OrangeFox finished its start-up and the metadata
# decryption): deletes the property again. The AOSP updater appends ro.boot.slot_suffix to the
# names of the dynamic_partitions_op_list and map_partition(), so ROM packages that already name
# system_a etc. created system_a_a and did not boot (29/11/2026).
if [ "$1" = clear ]; then
    [ -z "$(getprop ro.boot.slot_suffix)" ] || /system/bin/resetprop --delete ro.boot.slot_suffix
    exit 0
fi
misc=/dev/block/by-name/misc
suffix=_a
if [ -b "$misc" ]; then
    head=$(dd if="$misc" bs=1 skip=2048 count=8 2>/dev/null | tr -d '\000')
    case "$head" in
        _aBCAB) suffix=_a ;;
        _bBCAB) suffix=_b ;;
    esac
fi
[ -n "$(getprop ro.boot.slot_suffix)" ] || setprop ro.boot.slot_suffix "$suffix"
