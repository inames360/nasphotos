# Finds the busybox of Magisk, KernelSU or APatch.
for BB in /data/adb/magisk/busybox /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox; do [ -x "$BB" ] && break; done
export BB
