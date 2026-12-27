#!/system/bin/sh
export NP_MOD=${0%/*} ASH_STANDALONE=1
. "$NP_MOD/lib/bb.sh"
[ -d /data/adb/nasphotos ] || exit 0
"$BB" setsid "$BB" ash "$NP_MOD/lib/daemon.sh" >/dev/null 2>&1 </dev/null &
