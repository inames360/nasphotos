# Everything that talks to Android. The PC test replaces this file with a simulation.
SDK=$(getprop ro.build.version.sdk); SDK=${SDK:-0}
cur_user()     { am get-current-user 2>/dev/null | tr -d '\r\n '; }
unlocked()     { am get-started-user-state "$1" 2>/dev/null | grep -q RUNNING_UNLOCKED; }
switch_user()  { am switch-user "$1" >/dev/null 2>&1; }
booted()       { [ "$(getprop sys.boot_completed)" = 1 ]; }
wake_dismiss() { input keyevent KEYCODE_WAKEUP; wm dismiss-keyguard; }
screen_off_now() { input keyevent KEYCODE_SLEEP; }
screen_on()    { dumpsys power | grep -q 'mWakefulness=Awake'; }
photos_allow() {      # some systems take these away again after a while; without them Photos in a second space queues nothing
  cmd appops set --user "$1" "$PHOTOS_PKG" RUN_ANY_IN_BACKGROUND allow
  [ -z "$(getprop ro.miui.ui.version.name)" ] || cmd appops set --user "$1" "$PHOTOS_PKG" 10008 allow      # MIUI autostart
} >/dev/null 2>&1
photos_open() {
  photos_allow "$1"
  am start --user "$1" -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n "$PHOTOS_PKG/.home.HomeActivity" >/dev/null 2>&1 ||
    am start --user "$1" -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p "$PHOTOS_PKG" >/dev/null 2>&1
}
photos_restart() { am force-stop --user "$1" "$PHOTOS_PKG"; sleep 2; photos_open "$1"; }
parser_crashing() {   # the service that reads videos and HEIC photos dies and is started again, over and over
  local i=0
  while [ $i -lt 8 ]; do [ "$(getprop init.svc.mediaextractor)" = restarting ] && return 0; sleep 1; i=$((i + 1)); done
  return 1
}
parser_fix() {        # true when it switched from the phone maker's file reader to Android's own; undone by a restart of the phone
  local p=vendor.mm.enable.qcom_parser
  case "$(getprop $p)" in ''|0) return 1;; esac
  case "$SAFE_PARSER" in 0) return 1;; 2) ;; *) parser_crashing || return 1;; esac
  setprop $p 0; stop mediaextractor; start mediaextractor
  [ "$(getprop $p)" = 0 ] || { log "could not switch the video reader"; return 1; }
  log "switched to Android's own video reader"
}
scan_file() {         # $1 user, $2 URL-safe address, $3 plain path
  if [ "$SDK" -ge 30 ] && content call --user "$1" --uri content://media/ --method scan_file --arg "$3" 2>/dev/null | grep -q Result; then return 0; fi
  am broadcast --user "$1" -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "$2" >/dev/null 2>&1
}
media_dir()    { echo "/data/media/$1/DCIM/NASImport"; }
own_file()     { local o=1023; [ "$1" != 0 ] && o=${1}01023; chown $o:$o "$2" && chmod "$3" "$2"; }
photos_db_copy() {    # one database per signed-in account (gphotos0.db, gphotos1.db ...): take the one used last
  local f s; f=$(ls -t /data/user/"$1"/"$PHOTOS_PKG"/databases/gphotos[0-9]*.db 2>/dev/null | head -1); [ -n "$f" ] || return 1
  for s in '' -wal -shm; do rm -f "gp/gphotos0.db$s"; [ -f "$f$s" ] && cp "$f$s" "gp/gphotos0.db$s"; done
  [ -s gp/gphotos0.db ]
}
google_accounts() {   # names of the Google accounts in one space, lower case, one per line
  dumpsys account | accounts_of "$1"
}
powered()      { dumpsys battery | grep -Eq '(AC|USB|Wireless|Dock) powered: *true'; }
on_wifi()      { cat /sys/class/net/wlan*/operstate 2>/dev/null | grep -q '^up'; }
wifi_wanted()  { [ "$(settings get global wifi_on)" != 0 ] && [ "$(settings get global airplane_mode_on)" != 1 ]; }
in_call()      { dumpsys telephony.registry | grep -Eq 'mCallState=[12]'; }
restart_phone() { /system/bin/reboot; }      # with the full path: busybox has a reboot that does not shut down cleanly
health() {            # prints the reason when something is wrong
  local m b l t why
  [ "$(id -u)" = 0 ] || { echo "no root"; return 1; }
  why=$(config_problem); [ -z "$why" ] || { echo "$why"; return 1; }
  if [ -n "$REQUIRE_MODULE" ]; then
    m=/data/adb/modules/$REQUIRE_MODULE
    [ -d "$m" ] && [ ! -f "$m/disable" ] && [ ! -f "$m/remove" ] || { echo "module $REQUIRE_MODULE is missing or disabled"; return 1; }
    if [ -d "$m/zygisk" ] && [ -x /data/adb/magisk/busybox ] && ! ls /data/adb/modules | grep -qi -e zygisksu -e rezygisk; then
      magisk --sqlite "SELECT value FROM settings WHERE key='zygisk'" | grep -q 'value=1' || { echo "Zygisk is off"; return 1; }
    fi
  fi
  on_wifi || { echo "not on Wi-Fi"; return 1; }
  b=$(dumpsys battery | tr -d '\r'); l=$(echo "$b" | sed -n 's/^ *level: *//p' | head -1); t=$(echo "$b" | sed -n 's/^ *temperature: *//p' | head -1)
  [ "${t:-0}" -lt $((MAX_TEMP * 10)) ] || { echo "phone too hot"; return 1; }
  [ "${l:-0}" -ge "$MIN_BATTERY" ] || { echo "battery only $l%"; return 1; }
  powered || [ "$l" -ge 50 ] || { echo "battery $l% and not charging"; return 1; }
}
free_mb()      { df -m /data | awk 'END { print $(NF-2) }'; }
wake_lock()    { echo nasphotos > /sys/power/wake_lock; } 2>/dev/null
wake_unlock()  { echo nasphotos > /sys/power/wake_unlock; } 2>/dev/null
notify()       { su 2000 -c "cmd notification post -S bigtext -t 'NAS Photos' nasphotos '$(printf '%s' "$1" | tr -d "'")'" >/dev/null 2>&1; }
