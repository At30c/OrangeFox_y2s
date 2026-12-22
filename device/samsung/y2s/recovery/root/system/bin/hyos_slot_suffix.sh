#!/system/bin/sh
# HyOS990 on the Galaxy S20+ uses virtual A/B: the logical partitions carry a slot suffix
# (system_a, system_b, ...), while boot and recovery are not slotted and S-Boot knows nothing about
# slots. Run by init.recovery.exynos990.rc on "fs", before the recovery starts:
# - hyos_slot recovery-slot reads the slot table of the HyOS990 kernel in misc and gives the slot to
#   show: the last booted one when it is confirmed, else the confirmed one (so after an update that
#   did not finish booting, the recovery shows the old, working system);
# - ro.boot.slot_suffix gets that slot: the vendor fstab of the system marks its logical partitions
#   slotselect, and the metadata decryption reads that fstab (libfs_mgr refuses it without a suffix;
#   it checks the property before the kernel command line, and S-Boot does not pass the recovery
#   header command line);
# - recovery.fstab and twrp.flags name the slot _a partitions; for _b they are rewritten here.
# "clear" (once OrangeFox finished its start-up): deletes ro.boot.slot_suffix again, because the AOSP
# updater appends it to the names of ROM packages that already say system_a (system_a_a, OrangeFox_y2s
# 29/11/2026; HyOS990 package.sh refuses to install while it is set). hyos.recovery.slot keeps it.
# In fastboot mode it stays: the boot control HAL of fastbootd reads it to know the current slot.
# By At30c, Apache-2.0.
if [ "$1" = clear ]; then
    [ "$(getprop sys.usb.config)" != fastboot ] || exit 0
    [ -z "$(getprop ro.boot.slot_suffix)" ] || /system/bin/resetprop --delete ro.boot.slot_suffix
    exit 0
fi
suffix=$(/system/bin/hyos_slot recovery-slot 2>/dev/null)
case "$suffix" in _a|_b) ;; *) suffix=_a ;; esac
[ -n "$(getprop ro.boot.slot_suffix)" ] || setprop ro.boot.slot_suffix "$suffix"
setprop hyos.recovery.slot "$suffix"
echo "hyos_slot_suffix: the recovery uses slot $suffix" > /dev/kmsg
[ "$suffix" = _a ] && exit 0
for f in /system/etc/recovery.fstab /system/etc/twrp.flags /etc/recovery.fstab /etc/twrp.flags; do
    [ -f "$f" ] || continue
    sed -i -e 's#^\([a-z_]*\)_a\([[:space:]]\)#\1_b\2#' \
        -e 's#\(/dev/block/mapper/[a-z_]*\)_a\([[:space:]]\)#\1_b\2#' "$f"
done
exit 0
