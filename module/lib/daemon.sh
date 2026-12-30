# Runs from boot. Starts one run a day at a random time in the window, plus runs asked for by hand.
. "$NP_MOD/lib/load.sh"
echo "$$ $(boot_id)" > ../daemon.pid
lock_alive || unlock       # left over from a power cut
log "daemon started"
why=
parser_done=
done_day=             # also kept here: the database may be locked when the run ends, and a day must never run twice
day_done() { done_day=$day; kv_set last_day "$day"; }
tick() {
  local x only rc day plan now
  [ -n "$parser_done" ] || { parser_done=1; [ "$SAFE_PARSER" != 2 ] || parser_fix; }
  if [ -f ../run_now ]; then
    x=$(cat ../run_now); rm -f ../run_now
    only=${x#* }; [ "$only" = "$x" ] && only=
    run_all "${x%% *}" "$only"; rc=$?
    [ $rc -gt 1 ] && { log "manual run not started: $WHY"; notify "Not started: $WHY"; }
    return
  fi
  [ "$(kv_get enabled)" = 1 ] || return
  if powered; then wake_lock; else wake_unlock; fi          # keep the clock running while on the charger
  day=$(date +%F); [ "$(kv_get last_day)" = "$day" ] && return
  [ "$done_day" = "$day" ] && { kv_set last_day "$day"; return; }
  plan=$(kv_get plan)
  if [ "${plan% *}" != "$day" ]; then
    plan="$day $(rand_between "$(to_min "$START_FROM")" "$(to_min "$START_TO")")"; kv_set plan "$plan"; why=
  fi
  now=$(now_min); [ "$now" -ge "${plan#* }" ] || return
  if [ "$now" -ge "$(to_min "$GIVE_UP")" ]; then
    day_done; log "no upload today: ${why:-phone was off}"; notify "No upload tonight: ${why:-phone was off}"; return
  fi
  run_all "" ""; rc=$?
  case $rc in
    3) ;;
    4) why=$WHY; log "cannot start: $WHY - next try in 10 min"; sleep 600;;
    *) day_done; [ $rc -eq 2 ] && notify "No upload tonight: $WHY";;
  esac
}
[ -n "$NP_NOLOOP" ] || while :; do sleep 60; booted && tick; done
