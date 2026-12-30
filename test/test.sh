#!/bin/dash
# Tests the engine on the PC with a simulated phone, NAS and Google Photos.  dash test.sh <empty work folder>
T=$(cd "$(dirname "$0")" && pwd); export SIM="${1:?work folder}" NP_MOD="$T/../module" NP_SIM="$T/sim"
export NP_DATA="$SIM/data" SQLITE="$T/sim/sqlite" RCLONE="$T/sim/rclone" SQLITE_EXE="${SQLITE_EXE:-$(command -v sqlite3 || echo "$T/../../platform-tools/sqlite3.exe")}" TZ=UTC-8
[ -z "$(ls -A "$SIM")" ] || { echo "work folder is not empty"; exit 1; }
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "ok    $1"; else fail=$((fail+1)); echo "FAIL  $1: got [$2] want [$3]"; fi; }
has() { case "$2" in *"$3"*) pass=$((pass+1)); echo "ok    $1";; *) fail=$((fail+1)); echo "FAIL  $1: [$2] has no [$3]";; esac; }
np() { dash "$NP_MOD/nasphotos" "$@"; }
runner='echo $$ > $SIM/runner; . $NP_MOD/lib/load.sh; run_all "$0" "$1"; echo "rc=$? $WHY"'
run() { dash -c "$runner" "$1" "$2"; }
q() { echo "$1" | "$SQLITE" -batch "$NP_DATA/state.db"; }
st() { q "select status||ifnull(':'||note,'') from files where src='$1'"; }
nasfile() { mkdir -p "$(dirname "$SIM/nas/$1")"; echo "$1" > "$SIM/nas/$1"; truncate -s $(( $2 + ${#1} + 1 )) "$SIM/nas/$1"; touch -d "$3" "$SIM/nas/$1"; }
phone() { ls "$SIM/media/$1/DCIM/NASImport" 2>/dev/null | wc -l | tr -d ' '; }

mkdir -p "$NP_DATA/accounts" "$SIM/nas/home/Photos" "$SIM/nas/homes/ping/Photos"
printf "START_FROM=19:30\nSTOP_IF_CHARGED=1\n" > "$NP_DATA/config.sh"     # an old, short config must keep working
printf 'me|0|home/Photos|2026|2026-01-01|me.sha\nping|10|homes/ping/Photos|2026|2026-07-01|ping.sha\n' > "$NP_DATA/accounts.conf"
printf 'me@example.com' | sha256sum | cut -c1-64 | tr 'a-f' 'A-F' > "$NP_DATA/accounts/me.sha"
printf 'ping@example.com' | sha256sum | cut -c1-64 > "$NP_DATA/accounts/ping.sha"
cat > "$SIM/dumpsys_account" <<'X'
User UserInfo{0:Owner:13}:
  Accounts: 2
    Account {name=Me@example.com, type=com.google}
    Account {name=123, type=com.xiaomi}

  AccountId, Action_Type, timestamp
    Account {name=old@example.com, type=com.google}

User UserInfo{10:security space:13}:
  Accounts: 1
    Account {name=ping@example.com, type=com.google}

X
echo 0 > "$SIM/user"; echo 90000 > "$SIM/free_mb"
for u in 0 10; do echo "create table local_media(dedup_key,filename,filepath,has_upload_permanently_failed,duration); create table remote_media(dedup_key,filename,size_bytes,quota_charged_bytes,server_creation_timestamp); insert into remote_media values('x','IMG_OLD.JPG',1013,1013,1000);" | "$SQLITE" -batch "$SIM/g$u.db"; done
P=homes/ping/Photos
nasfile "home/Photos/a/IMG_1.jpg" 1000 '2026-12-20 10:00'
nasfile "home/Photos/a/last year.jpg" 1000 '2025-12-31 10:00'
nasfile "$P/x/照片 一.jpg" 2000 '2026-07-02 10:00'
nasfile "$P/x/it's 100% #1.HEIC" 2000 '2026-07-03 10:00'
nasfile "$P/y/IMG_1.jpg" 3000 '2026-08-01 10:00'
nasfile "$P/z/IMG_1.jpg" 4000 '2026-08-02 10:00'
nasfile "$P/z/@eaDir/thumb.jpg" 100 '2026-08-02 10:00'
nasfile "$P/z/raw.cr3" 100 '2026-08-02 10:00'
nasfile "$P/z/refuse.mp4" 100 '2026-08-03 10:00'
nasfile "$P/early.jpg" 500 '2026-02-01 10:00'
printf '%1013s' x > "$SIM/nas/$P/IMG_OLD.JPG"; touch -d '2026-07-01 08:00' "$SIM/nas/$P/IMG_OLD.JPG"

G=$2; group() { [ -z "$G" ] || [ "$G" = "$1" ]; }
if group limits; then
echo "== limit switch"
has "default is GB" "$(np limit)" "6-12 GB"
has "set files range" "$(np limit files 200 2000)" "200-2000 files"
has "one number = fixed" "$(np limit files 300)" "300 files per"
has "set GB" "$(np limit gb 2 20)" "2-20 GB"
has "toggle to files keeps numbers" "$(np limit toggle)" "300 files per"
has "toggle back to GB" "$(np limit toggle)" "2-20 GB"
for bad in "gb 1" "gb 21" "gb 5 25" "files 199" "files 2001" "files 900 300" "gb 2.5" "gb -3" "pics 300"; do np limit $bad >/dev/null 2>&1; ok "refuses: $bad" $? 1; done
has "bad input changed nothing" "$(np limit)" "2-20 GB"
r=$(NP_NOLOOP=1 dash -c '. $NP_MOD/lib/load.sh; a=$(limit_today t 2026-01-01); b=$(limit_today t 2026-01-01); [ $a = $b ] && [ $a -ge 2048 ] && [ $a -le 20480 ] && echo same; limit_set files 200 2000; lo=9999; hi=0; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do v=$(limit_today t d$i); [ $v -lt $lo ] && lo=$v; [ $v -gt $hi ] && hi=$v; done; [ $lo -ge 200 ] && [ $hi -le 2000 ] && [ $lo != $hi ] && echo range')
ok "daily amount is random, inside the range, and kept for the day" "$(echo $r)" "same range"

fi; if group runs; then
echo "== check only"
has "check runs" "$(np check)" "0 photos"
ok "nothing copied" "$(phone 0)$(phone 10)" 00
ok "ping order: from July first, then earlier" "$(cut -f3 "$NP_DATA/logs/dry_ping.tsv" | tr '\n' '|')" "x/照片 一.jpg|x/it's 100% #1.HEIC|y/IMG_1.jpg|z/IMG_1.jpg|z/refuse.mp4|early.jpg|"

echo "== power cut in the middle"
echo 3 > "$SIM/cut_after"; run "" "" >/dev/null 2>&1; unlink "$SIM/cut_after"
ok "one file was cut off" "$(q "select count(*) from files where status='copying'")" 1
echo "== normal run after the restart"
unset HOME       # as after a real start of the phone
r=$(run "" ""); has "finishes" "$r" "rc=0"
ok "all finished" "$(q "select account,status,count(*) from files group by 1,2" | tr '\n' ' ')" "me|cleaned|1 ping|cleaned|5 ping|refused|1 "
ok "phone copies gone" "$(phone 0)$(phone 10)" 00
ok "back in space 0" "$(cat "$SIM/user")" 0
ok "same names kept apart" "$(q "select count(distinct name) from files where account='ping'")" 6
ok "nothing sent twice" "$(echo "select count(*),count(distinct dedup_key) from remote_media" | "$SQLITE" "$SIM/g10.db")" "6|6"
ok "special characters in scan address" "$(grep -c "it's%20100%25%20%231.HEIC" "$SIM/scans" | sed 's/[1-9][0-9]*/yes/')" yes
has "notification sent" "$(tail -1 "$SIM/notes")" "ping: "
ok "NAS untouched" "$(find "$SIM/nas" -type f | wc -l | tr -d ' ')" 11
sleep 1; has "second run sends nothing" "$(run "" "")" "me: 0 photos, 0 MB. ping: 0 photos"

fi; if group amounts; then
run "" "" >/dev/null
echo "== amount by number of files"
i=1; while [ $i -le 12 ]; do nasfile "$P/n/N$i.jpg" $i "2026-09-01 10:$((i+10))"; i=$((i+1)); done
has "extra run of 5 files" "$(run 5files ping)" "ping: 5 photos"
ok "oldest first" "$(q "select group_concat(name) from (select name from files where src like 'n/%' order by mtime)")" "N1.jpg,N2.jpg,N3.jpg,N4.jpg,N5.jpg"
fi; if group sizes; then
run "" "" >/dev/null
echo "== amount by size"
for i in 1 2 3 4; do nasfile "$P/big/B$i.mp4" 419430400 "2026-10-0$i 10:00"; done
has "1 GB = 3 files of 400 MB" "$(run 1gb ping)" "ping: 3 photos, 1200 MB"
fi; if group daily; then
run "" "" >/dev/null
echo "== daily limit counts what was already sent"
np limit files 200 >/dev/null; q "insert into files select 'ping','fake/'||value,'f'||value,1,'','cleaned',strftime('%s','now')-5,0,'' from generate_series(1,197)" 2>/dev/null
sleep 1; has "limit reached: nothing sent" "$(run "" ping)" "ping: 0 photos"

fi; if group problems; then
run "" "" >/dev/null
echo "== problems"
touch "$SIM/no_wifi"; has "no Wi-Fi: does not start" "$(run 1gb "")" "rc=4 not on Wi-Fi"; unlink "$SIM/no_wifi"
touch "$SIM/nas_down"; has "NAS down: reported" "$(run 1gb ping)" "NAS not reachable"; unlink "$SIM/nas_down"
touch "$SIM/screen_on"; has "phone in use: does not switch" "$(run 1gb ping)" "phone is in use"; unlink "$SIM/screen_on"
sed -i 's/ping@example/other@example/; ' "$SIM/dumpsys_account"; has "wrong account: refused" "$(run 1gb ping)" "wrong Google account"; sed -i 's/other@example/ping@example/' "$SIM/dumpsys_account"
echo 10400 > "$SIM/free_mb"; has "phone full" "$(run 1gb ping)" "storage is low"; echo 90000 > "$SIM/free_mb"
np pause >/dev/null; has "pause" "$(run 1gb ping)" "rc=2 paused"; np resume >/dev/null
nasfile "$P/c/charged.jpg" 777 '2026-11-01 10:00'; touch "$SIM/charge"
has "storage charged: stops" "$(run 1gb ping)" "charged storage"; ok "STOP file made" "$([ -e "$NP_DATA/STOP" ] && echo yes)" yes
has "stays stopped" "$(run 1gb "")" "rc=2"; unlink "$SIM/charge"; np resume >/dev/null
ok "lock released" "$([ -d "$NP_DATA/lock" ] && echo held || echo free)" free
ok "always back in space 0" "$(cat "$SIM/user")" 0

fi; if group clips; then
run "" "" >/dev/null; echo "CHECK_MIN=55" >> "$NP_DATA/config.sh"
echo "== clips that Google Photos does not send"
nasfile "$P/s/tiny1.MOV" 300 '2026-11-01 10:00'
has "short clip alone: no proof that uploads work, kept" "$(run 1gb ping)" "1 files continue"; ok "still waiting" "$(st s/tiny1.MOV)" "on_phone:"
nasfile "$P/s/a.jpg" 800 '2026-11-02 10:00'
has "a stuck clip does not hold up new photos" "$(run 1gb ping)" "rc=0"; ok "new photo sent" "$(st s/a.jpg)" "cleaned:"
ok "short clip is given up" "$(st s/tiny1.MOV)" "refused:removed"; ok "its phone copy is gone" "$(phone 10)" 0
ok "the original stays on the NAS" "$([ -s "$SIM/nas/$P/s/tiny1.MOV" ] && echo yes)" yes
sleep 1; has "and it is not tried again" "$(run 1gb ping)" "ping: 0 photos"
fi; if group stuck; then
run "" "" >/dev/null; echo "CHECK_MIN=55" >> "$NP_DATA/config.sh"
echo "== normal files that do not move"
nasfile "$P/s/hang.mp4" 900 '2026-11-03 10:00'; nasfile "$P/s/b.jpg" 901 '2026-11-03 11:00'; echo 0 > "$SIM/clock"
has "one stuck normal file: run ends" "$(run 1gb ping)" "1 files continue"; ok "without waiting the full five hours" "$([ "$(cat "$SIM/clock")" -lt 16000 ] && echo yes)" yes
ok "a normal file is never given up" "$(st s/hang.mp4)" "on_phone:"
fi; if group reader; then
run "" "" >/dev/null; echo "CHECK_MIN=55" >> "$NP_DATA/config.sh"
echo "== crashing video reader"
touch "$SIM/parser_bad"; nasfile "$P/s/c.jpg" 902 '2026-11-04 10:00'; run 1gb ping >/dev/null
ok "crashing video reader is replaced, upload goes on" "$(cat "$SIM/parser_fixed") $(st s/c.jpg)" "p cleaned:"
fi; if group many; then
run "" "" >/dev/null; echo "CHECK_MIN=55" >> "$NP_DATA/config.sh"
echo "== many stuck files"
export FEW_LEFT=2; i=1; while [ $i -le 3 ]; do nasfile "$P/m/M$i.jpg" $((i + 950)) "2026-11-05 10:$((i+10))"; i=$((i+1)); done; touch "$SIM/stuck"; run 1gb ping >/dev/null
nasfile "$P/s/late.jpg" 990 '2026-11-06 10:00'; has "many stuck files: nothing new on top" "$(run 1gb ping)" "earlier files are still uploading"; ok "not copied" "$(st s/late.jpg)" ""
unlink "$SIM/stuck"; has "and all go on later" "$(run 1gb ping)" "rc=0"; ok "sent" "$(st s/late.jpg)" "cleaned:"
fi; if group timer; then
echo "== daily timer"
t() { NP_NOLOOP=1 dash -c 'now=$0; . $NP_MOD/lib/daemon.sh; now_min() { echo '"$1"'; }; tick'; }
: > "$SIM/notes"; t 1200; ok "off by default" "$(cat "$SIM/notes")" ""
np enable >/dev/null; q "delete from kv where k in ('plan','last_day')"
t 1169; ok "before 19:30: waits" "$(wc -l < "$SIM/notes" | tr -d ' ')" 0
p=$(q "select substr(v,12)+0 between 1170 and 1320 from kv where k='plan'"); ok "planned between 19:30 and 22:00" "$p" 1
t 1321; ok "runs once" "$(wc -l < "$SIM/notes" | tr -d ' ')" 1
t 1330; ok "not twice a day" "$(wc -l < "$SIM/notes" | tr -d ' ')" 1
q "delete from kv where k='last_day'; create trigger nolast before insert on kv when new.k='last_day' begin select raise(abort,'locked'); end;"; : > "$SIM/notes"
NP_NOLOOP=1 dash -c '. $NP_MOD/lib/daemon.sh; now_min() { echo 1330; }; tick; tick; echo "drop trigger nolast;" | $SQLITE -batch ../state.db; tick' 2>/dev/null
ok "database locked at the end: still once a day" "$(wc -l < "$SIM/notes" | tr -d ' ')" 1
ok "and the day is noted later" "$(q "select v from kv where k='last_day'")" "$(date +%F)"
q "delete from kv where k='last_day'"; t 1415; has "too late: notifies" "$(tail -1 "$SIM/notes")" "No upload tonight"
fi; if group wifi; then
echo "== hanging Wi-Fi"
w() { NP_NOLOOP=1 dash -c '. $NP_MOD/lib/daemon.sh; i=0; while [ $i -lt '"$1"' ]; do wifi_watch; i=$((i+1)); done'; }
boots() { cat "$SIM/reboots" 2>/dev/null | wc -l | tr -d ' '; }
touch "$SIM/no_wifi"; w 4; ok "off by default" "$(boots)" 0
echo "WIFI_RESTART_MIN=3" >> "$NP_DATA/config.sh"
w 2; ok "short outage: no restart" "$(boots)" 0
for c in unplugged wifi_off call screen_on; do touch "$SIM/$c"; w 4; ok "no restart: $c" "$(boots)" 0; unlink "$SIM/$c"; done
q "create trigger nowifi before insert on kv when new.k='wifi_restart' begin select raise(abort,'locked'); end;"; w 4 2>/dev/null; ok "cannot note it down: no restart" "$(boots)" 0; q "drop trigger nowifi"
w 4; ok "restarts" "$(boots)" 1; w 7; ok "once a day" "$(boots)" 1
q "update kv set v='2026-01-01' where k='wifi_restart'"; w 4; ok "again on another day" "$(boots)" 2
unlink "$SIM/no_wifi"; q "update kv set v='2026-01-01' where k='wifi_restart'"; w 4; ok "Wi-Fi fine: no restart" "$(boots)" 2
fi; if group config; then
echo "== configuration"
cp "$NP_DATA/config.sh" "$SIM/c"; cp "$NP_DATA/accounts.conf" "$SIM/a"
chk() { dash -c ". \$NP_MOD/lib/load.sh; config_problem"; }
ok "short old config is fine" "$(chk)" ""
rm -f "$NP_DATA/config.sh"; ok "no config at all is fine" "$(chk)" ""
for c in "START_FROM=25:00" "GIVE_UP=7pm" "CHECK_MIN=0" "IDLE_MIN=x" "SAFE_PARSER=on" "WIFI_RESTART_MIN=-1" "START_TO=23:45"; do echo "$c" > "$NP_DATA/config.sh"; has "refuses $c" "$(chk)" "config.sh:"; done
cp "$SIM/c" "$NP_DATA/config.sh"
for a in "me|x|home/Photos|2026|2026-01-01|me.sha" "me|0||2026|2026-01-01|me.sha" "me|0|home|26|2026-01-01|me.sha" "me|0|home|2026|1/1/2026|me.sha" "me|0|home|2026|2026-01-01|../x" "a b|0|home|2026|2026-01-01|me.sha" "me|0|home|2026|2026-01-01|new.sha"; do echo "$a" > "$NP_DATA/accounts.conf"; ok "refuses account line: $a" "$([ -n "$(chk)" ] && echo refused)" refused; done
sed "s/\$/\r/" "$SIM/a" > "$NP_DATA/accounts.conf"; ok "Windows line ends are fine" "$(chk)" ""
rm -f "$NP_DATA/accounts/me.sha"; has "account must be confirmed first" "$(run "" "")" "not confirmed yet"
has "trust hides the address" "$(np trust me)" "me***@example.com"
ok "trust is enough" "$(chk)" ""
touch "$NP_DATA/rclone.conf"; has "doctor finds nothing wrong" "$(np doctor)" "No problems found"
echo "alter table remote_media rename column quota_charged_bytes to other;" | "$SQLITE" "$SIM/g0.db"
has "unknown Google Photos version: doctor says so" "$(np doctor)" "PROBLEM  me: this version of Google Photos"
has "unknown Google Photos version: nothing is sent" "$(run 1gb me)" "cannot read Google Photos"; ok "nothing copied" "$(phone 0)" 0
fi; if group app; then
echo "== phone app and restarts"
boot=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || echo none)
r=$(np app); has "answers before the first run" "$r" "account=ping|0|0|0||0|0"; has "answer is complete" "$r" "end=1"
has "standard limits" "$r" "gb=6 12"
np limit files 300 900 >/dev/null; has "shows the new limit" "$(np app | tr "\n" " ")" "limit_mode=files gb=6 12 files=300 900"
np run 2gb ping >/dev/null; has "shows a waiting request" "$(np app)" "pending=2gb ping"; unlink "$NP_DATA/run_now"
mkdir "$NP_DATA/lock"; echo "$$ other-boot" > "$NP_DATA/lock/pid"; ok "lock from before a restart: not running" "$(np app | grep -c "^running")" 0
has "lock from before a restart: next run starts" "$(run 1gb ping)" "rc=0"
mkdir "$NP_DATA/lock"; echo "$$ $boot" > "$NP_DATA/lock/pid"; echo "ping|copy|3|9" > "$NP_DATA/stage"
has "shows the current step" "$(np app)" "stage=ping|copy|3|9"; has "second run is refused" "$(run 1gb ping)" "rc=3"
unlink "$NP_DATA/lock/pid"; rmdir "$NP_DATA/lock"
r=$(np app); has "counts after the run" "$r" "account=ping|5|0|1|0|6|6"; ok "no step left over after a run" "$(np app | grep -c "^running")" 0
touch "$SIM/no_wifi"; has "shows the problem" "$(np app)" "problem=not on Wi-Fi"; unlink "$SIM/no_wifi"
touch "$SIM/nas_down"; run 1gb ping >/dev/null; has "remembers which NAS folder failed" "$(np app)" "nas_error=homes/ping/Photos"; unlink "$SIM/nas_down"
nasfile "$P/later.jpg" 700 '2026-11-05 10:00'; run 1gb ping >/dev/null; ok "forgets it once the folder works" "$(np app | grep -c nas_error)" 0
np pause >/dev/null; has "shows the pause" "$(np app)" "paused=paused by hand"; np resume >/dev/null
printf "[nas]\ntype = smb\nhost = 10.0.0.1\nuser = reader\npass = SECRET\n" > "$NP_DATA/rclone.conf"; r=$(np app); has "shows NAS address and user" "$r" "nas=10.0.0.1|reader"; ok "never shows the password" "$(echo "$r" | grep -c SECRET)" 0
fi
echo; echo "passed $pass, failed $fail"; [ $fail = 0 ]
