#!/system/bin/sh
# The module's button in the Magisk app: shows the state; volume keys change the limit or start a run.
N=/data/adb/modules/nasphotos/nasphotos
sh $N status
echo; echo "Volume UP: switch the limit (GB / number of files)"; echo "Volume DOWN: upload 2 GB per account now"; echo "Nothing for 10 seconds: close"
k=$(timeout 10 getevent -lqc 40 2>/dev/null | grep -m1 -oE 'KEY_VOLUME(UP|DOWN)')
case "$k" in
  KEY_VOLUMEUP) sh $N limit toggle;;
  KEY_VOLUMEDOWN) sh $N run 2gb;;
esac
