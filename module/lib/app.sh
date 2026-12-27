# The state for the phone app, one "name=value" per line. Read only.
echo "api=1"
echo "enabled=$(kv_get enabled)"
echo "window=$START_FROM-$START_TO"
plan=$(kv_get plan); day=$(date +%F)
if [ "$(kv_get last_day)" = "$day" ]; then echo "today=done"; elif [ "${plan% *}" = "$day" ]; then m=${plan#* }; printf 'today=%02d:%02d\n' $((m / 60)) $((m % 60)); fi
[ -e ../STOP ] && echo "paused=$(head -1 ../STOP)"
lock_alive && echo "running=1" && [ -f ../stage ] && echo "stage=$(head -1 ../stage)"
[ -f ../run_now ] && echo "pending=$(head -1 ../run_now)"
read -r p b 2>/dev/null < ../daemon.pid && [ "$b" = "$(boot_id)" ] && kill -0 "$p" 2>/dev/null && echo "daemon=1"
why=$(health) || echo "problem=$why"
limit_load; echo "limit_mode=$LIMIT_MODE"
for k in gb files; do
  a=$(kv_get limit_${k}_min); b=$(kv_get limit_${k}_max)
  [ $k = gb ] && echo "gb=${a:-6} ${b:-12}" || echo "files=${a:-500} ${b:-1000}"
done
echo "idle=$IDLE_MIN"
echo "last=$(kv_get last_result)"
if [ -f ../rclone.conf ]; then echo "nas=$(sed -n 's/^host = //p' ../rclone.conf | head -1)|$(sed -n 's/^user = //p' ../rclone.conf | head -1)"; fi
[ -f ../nas_error ] && echo "nas_error=$(head -1 ../nas_error)"
since=$(kv_get run_began); since=${since:-9999999999}
[ -f ../accounts.conf ] && tr -d '\r' < ../accounts.conf | while IFS='|' read -r name rest; do
  case "$name" in ''|'#'*|*[!A-Za-z0-9_-]*) continue;; esac
  # name|finished|waiting|refused|left on the NAS|this batch|of it finished
  echo "account=$name|$(db "select ifnull(sum(status='cleaned'),0)||'|'||ifnull(sum(status in ('on_phone','uploaded')),0)||'|'||ifnull(sum(status='refused'),0)||'|'||ifnull((select v from kv where k='left_$name'),'')||'|'||ifnull(sum(pushed>=$since),0)||'|'||ifnull(sum(pushed>=$since and status in ('cleaned','refused')),0) from files where account='$name';" </dev/null)"
done
echo "end=1"
