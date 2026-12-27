# A whole run over all accounts. Results: 0 ok, 1 ran with a problem, 2 paused, 3 another run is active, 4 could not start.
boot_id() { cat /proc/sys/kernel/random/boot_id 2>/dev/null || echo none; }
lock_alive() {        # a lock from before a restart does not count, even if its process number is in use again
  local p b; read -r p b 2>/dev/null < ../lock/pid || return 1
  [ "$b" = "$(boot_id)" ] && kill -0 "$p" 2>/dev/null
}
lock() {
  if ! mkdir ../lock 2>/dev/null; then lock_alive && return 1; fi
  echo "$$ $(boot_id)" > ../lock/pid
}
unlock() { rm -f ../lock/pid ../stage; rmdir ../lock 2>/dev/null; }

run_all() {           # $1 extra amount or empty, $2 only this account or empty
  local rc try name user folder year from hash msg= bad=0 day began n sent why
  [ -e ../STOP ] && { WHY="paused (STOP file)"; log "$WHY"; return 2; }
  why=$(health) || { WHY=$why; return 4; }
  lock || { WHY="another run is active"; return 3; }
  trap 'unlock; wake_unlock; exit 1' INT TERM
  wake_lock; rotate_log; day=$(date +%F); began=$(date +%s)
  # an ordinary run counts everything sent since midnight
  [ -z "$1" ] && began=$(( began - $(now_min) * 60 - 59 ))
  [ -n "$DRY" ] || kv_set run_began "$(date +%s)"
  log "run start${1:+ (extra $1)}${DRY:+ (check only)}, limit: $(limit_text)"
  tr -d "\r" < ../accounts.conf > accounts.tsv
  while IFS='|' read -r name user folder year from hash <&3; do
    case "$name" in ''|'#'*) continue;; esac
    [ -n "$2" ] && [ "$2" != "$name" ] && continue
    n=$(date +%s); try=1
    while :; do
      run_account "$name" "$user" "$folder" "$year" "$from" "$hash" "$day" "$began" "$1"; rc=$?
      [ $rc -eq 1 ] && [ $try -lt 3 ] && [ -z "$DRY" ] || break
      stage retry; log "$name: $WHY - trying again in $((try * 5)) min"; sleep $((try * 300)); try=$((try + 1))
    done
    sent=$(db "select count(*)||' photos, '||(ifnull(sum(size),0)/1048576)||' MB' from files where account='$name' and pushed>=$n and status in ('on_phone','cleaned');")
    if [ $rc -eq 0 ]; then msg="$msg$name: $sent${WHY:+ ($WHY)}. "; else bad=1; msg="$msg$name: PROBLEM, $WHY ($sent). "; fi
    log "$name: result $rc, $sent $WHY"
    [ -e ../STOP ] && break
  done 3< accounts.tsv
  STAGE_ACC=; go_space "$MAIN_USER" 60 || { bad=1; msg="${msg}Phone is still in the other space. "; }
  [ -e ../STOP ] && msg="STOPPED. $msg"
  kv_set last_result "$(date '+%F %H:%M') $msg"
  [ -z "$DRY" ] && notify "$msg"
  log "run end: $msg"; unlock; wake_unlock; trap - INT TERM
  WHY=$msg; return $bad
}
