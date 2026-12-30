# Simulated phone. State lives in $SIM.
sleep()        { echo "$1" >> "$SIM/slept"; echo $(( $(cat "$SIM/clock" 2>/dev/null || echo 0) + $1 )) > "$SIM/clock"; }
now_s()        { echo $(( $(date +%s) + $(cat "$SIM/clock" 2>/dev/null || echo 0) )); }
parser_fix()   { [ -e "$SIM/parser_bad" ] || return 1; unlink "$SIM/parser_bad"; echo p >> "$SIM/parser_fixed"; }
cur_user()     { cat "$SIM/user"; }
unlocked()     { :; }
switch_user()  { echo "$1" > "$SIM/user"; echo "$1" >> "$SIM/switches"; }
booted()       { :; }
wake_dismiss() { :; }
screen_off_now() { :; }
screen_on()    { [ -e "$SIM/screen_on" ]; }
photos_open()  { :; }
photos_restart() { echo r >> "$SIM/restarts"; }
scan_file()    { echo "$2" >> "$SIM/scans"; }
media_dir()    { echo "$SIM/media/$1/DCIM/NASImport"; }
own_file()     { [ -e "$2" ]; }
google_accounts() { accounts_of "$1" < "$SIM/dumpsys_account"; }
powered()      { [ ! -e "$SIM/unplugged" ]; }
on_wifi()      { [ ! -e "$SIM/no_wifi" ]; }
wifi_wanted()  { [ ! -e "$SIM/wifi_off" ]; }
in_call()      { [ -e "$SIM/call" ]; }
restart_phone() { echo x >> "$SIM/reboots"; }
health()       { local w; w=$(config_problem); [ -z "$w" ] || { echo "$w"; return 1; }; [ ! -e "$SIM/no_wifi" ] || { echo "not on Wi-Fi"; return 1; }; }
free_mb()      { cat "$SIM/free_mb"; }
wake_lock()    { :; }
wake_unlock()  { :; }
notify()       { echo "$1" >> "$SIM/notes"; }
photos_db_copy() {     # each look = Google has uploaded everything that is on the phone
  local f h s q r d n p; f="$SIM/g$1.db"
  echo "delete from local_media;" > "$SIM/g.sql"
  for p in "$SIM/media/$1/DCIM/NASImport/"*; do
    [ -f "$p" ] || continue; n=$(esc "${p##*/}"); s=$(stat -c %s "$p"); h="$s $(head -c 60 "$p" | tr -d "\000" | head -1 | md5sum | cut -c1-32)"; q=0; [ -e "$SIM/charge" ] && q=$s
    r=0; d=0; case "$n" in *refuse*) r=1;; *tiny*) d=67;; esac
    echo "insert into local_media values('$h','$n','/storage/emulated/$1/DCIM/NASImport/$n',$r,$d);" >> "$SIM/g.sql"
    [ $r = 1 ] || [ $d = 67 ] || [ -e "$SIM/stuck" ] || [ -e "$SIM/parser_bad" ] || case "$n" in *hang*) true;; *) false;; esac || echo "insert into remote_media select '$h','$n',$s,$q,strftime('%s','now')*1000 where not exists(select 1 from remote_media where dedup_key='$h');" >> "$SIM/g.sql"
  done
  "$SQLITE" -batch "$f" < "$SIM/g.sql"; cp "$f" gp/gphotos0.db
}
