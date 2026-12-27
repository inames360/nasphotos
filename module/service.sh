#!/system/bin/sh
export NP_MOD=${0%/*} ASH_STANDALONE=1
. "$NP_MOD/lib/bb.sh"
[ -d /data/adb/nasphotos ] || exit 0
# start it again if it ever ends
"$BB" setsid "$BB" ash -c 'while :; do "$BB" ash "$NP_MOD/lib/daemon.sh"; sleep 60; done' >/dev/null 2>&1 </dev/null &
