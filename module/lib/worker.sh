# One account from start to finish. Results: 0 ok, 1 try again, 2 stop and tell the user.
WHY=
FEW_LEFT=${FEW_LEFT:-20}           # this many stuck files must not hold up everything else
screen_idle() {       # waits until the screen has been off for IDLE_MIN minutes; $1 = how many minutes to wait at most
  local off=0 left=$(( $1 * 2 ))
  while [ $left -gt 0 ]; do
    if screen_on; then off=0; else off=$((off + 1)); [ $off -ge $((IDLE_MIN * 2)) ] && return 0; fi
    left=$((left - 1)); sleep 30
  done
  return 1
}
go_space() {          # brings a space to the front, never while somebody is using the phone
  local t=0 i woke=
  if [ "$(cur_user)" = "$1" ] && unlocked "$1"; then return 0; fi
  stage idle; screen_idle "${2:-60}" || { WHY="phone is in use"; return 1; }
  while [ $t -lt 4 ]; do
    [ "$(cur_user)" = "$1" ] || switch_user "$1"
    i=0
    while [ $i -lt 15 ]; do
      if [ "$(cur_user)" = "$1" ]; then
        unlocked "$1" && { [ -n "$woke" ] && screen_off_now; log "space $1 is in front"; return 0; }
        wake_dismiss; woke=1
      fi
      sleep 3; i=$((i + 1))
    done
    t=$((t + 1))
  done
  WHY="could not open space $1"; return 1
}
account_ok() {
  local a; a=$(google_accounts "$1")
  [ -n "$a" ] && [ "$(printf '%s\n' "$a" | wc -l)" -eq 1 ] || return 1
  [ "$(printf '%s' "$a" | sha256sum | cut -c1-64)" = "$(tr -d ' \r\n' < "../accounts/$2" | tr 'A-F' 'a-f')" ]
}

# Chooses files. $1 account, $2 min year, $3 start date, $4 mode (mb|files), $5 amount, $6 free MB to use
pick_files() {
  local off within; off=$(date +%z | sed 's/\(...\)\(..\)/\1:\2/')
  if [ "$4" = files ]; then within="rn<=$5"; else within="before_b<$5*1048576"; fi
  db "attach 'gp/gphotos0.db' as g;
drop table if exists l; create table l(t text, size integer, src text);
.mode ascii
.separator \"\\t\" \"\\n\"
.import list.tsv l
.mode list
.separator \"\\t\" \"\\n\"
    create temp table c as
      select src, cast(size as integer) size, datetime(t,'$off') mtime, replace(src, rtrim(src, replace(src,'/','')), '') name from l;
    drop table l;
    delete from c where size<=0 or cast(substr(mtime,1,4) as integer)<$2 or name like '.%'
      or lower(replace(name, rtrim(name, replace(name,'.','')), '')) not in ('jpg','jpeg','heic','heif','png','gif','webp','dng','mp4','mov','m4v','3gp');
    delete from c where src in (select src from files where account='$1');
    delete from c where exists (select 1 from files f where f.account='$1' and f.size=c.size and lower(f.name)=lower(c.name));
    create temp table have as select distinct lower(filename) n, size_bytes s from g.remote_media where filename is not null;
    create index temp.have_i on have(n, s);
    delete from c where exists (select 1 from have where n=lower(c.name) and s=c.size);
    drop table if exists pick;
    create table pick as select * from (
      select src, size, mtime, name, row_number() over w rn, sum(size) over w - size before_b
      from c window w as (order by mtime<'$3', mtime, src rows unbounded preceding))
      where $within and before_b+size<=$6*1048576 and before_b<20*1073741824;
    select count(*), ifnull(sum(size),0) from c;"
}
copy_picked() {       # $1 account, $2 user, $3 folder. Sets COPIED
  local dir src size mtime name dst used total fail=0; dir=$(media_dir "$2"); COPIED=0
  mkdir -p "$dir" && own_file "$2" "$dir" 775 || { WHY="cannot create the phone folder"; return 1; }
  db "select size, mtime, name, src from pick order by rn;" > pick.tsv || { WHY="state database error"; return 1; }
  total=$(wc -l < pick.tsv | tr -d ' ')
  while IFS="$TAB" read -r size mtime name src; do
    [ -e ../STOP ] && break
    stage copy $COPIED $total; dst=$name
    used=$(db "select count(*) from files where account='$1' and lower(name)=lower('$(esc "$name")');" </dev/null)
    [ "${used:-0}" != 0 ] && dst="${name%.*}_$(printf '%s' "$src" | md5sum | cut -c1-6).${name##*.}"
    db "insert or replace into files values('$1','$(esc "$src")','$(esc "$dst")',$size,'$mtime','copying',strftime('%s','now')+0,null,'');" </dev/null || { WHY="state database error"; return 1; }
    if nas_copy "$3" "$src" "$2" "$dst" "$size" </dev/null && own_file "$2" "$dir/$dst" 664; then
      db "update files set status='on_phone', pushed=strftime('%s','now')+0 where account='$1' and src='$(esc "$src")';" </dev/null || { WHY="state database error"; return 1; }
      scan_name "$2" "$dst" </dev/null; COPIED=$((COPIED + 1)); fail=0
    else
      db "delete from files where account='$1' and src='$(esc "$src")';" </dev/null
      log "$1: could not copy $src (tried 3 times)"; fail=$((fail + 1))
      [ $fail -ge 5 ] && { WHY="NAS stopped answering"; return 1; }
    fi
  done < pick.tsv
  return 0
}
wait_uploads() {      # $1 account, $2 user, $3 minutes
  local end last=-1 stall moved wifi rc now; stall=$(now_s); moved=$stall; wifi=$stall; end=$(( stall + $3 * 60 ))
  WAITING=$(waiting "$1")
  while [ "$WAITING" -gt 0 ]; do
    [ "$(now_s)" -ge $end ] && return 0
    stage upload
    sleep $((CHECK_MIN * 60))
    if on_wifi; then wifi=$(now_s)
    elif [ $(( $(now_s) - wifi )) -ge 1800 ]; then log "$1: no Wi-Fi, stopping for now"; return 0; fi
    # somebody opened the other space: wait until the phone is idle again, uploads pause meanwhile
    go_space "$2" 60 || continue
    check_uploads "$1" "$2"; rc=$?
    [ $rc -eq 2 ] && { WHY="Google charged storage for new photos"; return 2; }
    now=$(now_s)
    if parser_fix; then photos_restart "$2"; scan_waiting "$1" "$2"; fi
    if [ $rc -ne 0 ] || [ "$WAITING" != "$last" ]; then last=$WAITING; stall=$now; moved=$now
    elif [ "$WAITING" -le $FEW_LEFT ] && [ $((now - moved)) -ge 7200 ]; then
      log "$1: $WAITING files do not move, going on without them"; return 0
    elif [ $((now - stall)) -ge $((CHECK_MIN * 90)) ]; then      # the second look without any change
      log "$1: no progress for $(( (now - stall) / 60 )) min, reopening Google Photos"; photos_restart "$2"; scan_waiting "$1" "$2"; stall=$now
    fi
  done
  WHY=; return 0
}
# $1 name $2 user $3 folder $4 min year $5 start date $6 fingerprint file; $7 day, $8 time the run began, $9 extra ("5gb", "300files" or empty)
run_account() {
  local rc free mode amount got rest name; STAGE_ACC=$1; WHY=; COPIED=0; WAITING=0
  go_space "$2" "$IDLE_WAIT_MIN" || return 1
  stage check; account_ok "$2" "$6" || { WHY="wrong Google account in this space"; return 2; }
  [ -n "$DRY" ] || parser_fix
  photos_open "$2"
  # copies cut off by a power loss: remove and copy again
  db "select name from files where account='$1' and status='copying';" > part.txt
  while IFS= read -r name; do [ -n "$name" ] && rm_copy "$2" "$name"; done < part.txt
  db "delete from files where account='$1' and status='copying';"
  scan_waiting "$1" "$2"
  check_uploads "$1" "$2"; rc=$?
  [ $rc -eq 2 ] && { WHY="Google charged storage for new photos"; return 2; }
  [ $rc -ne 0 ] && { WHY="cannot read Google Photos"; return 1; }
  if [ "$WAITING" -gt 0 ]; then
    wait_uploads "$1" "$2" 30 || return 2
    [ "$WAITING" -gt $FEW_LEFT ] && { WHY="$WAITING earlier files are still uploading"; return 1; }
  fi
  if [ -n "$9" ]; then
    case "$9" in *files) mode=files; amount=${9%files};; *gb) mode=mb; amount=$(( ${9%gb} * 1024 ));; esac
  else
    amount=$(limit_today "$1" "$7"); limit_load; mode=$LIMIT_MODE; [ "$mode" = gb ] && mode=mb
  fi
  # what was already sent counts, so another attempt never exceeds the amount
  if [ $mode = files ]; then got="count(*)"; else got="ifnull(sum(size),0)/1048576"; fi
  amount=$(( amount - $(db "select $got from files where account='$1' and pushed>=$8;") ))
  if [ $amount -le 0 ]; then log "$1: today's amount is reached"; return 0; fi
  free=$(( $(free_mb) - KEEP_FREE_GB * 1024 )); [ $free -gt 500 ] || { WHY="phone storage is low"; return 1; }
  stage list; nas_ok "$3" && nas_list "$3" || { WHY="NAS not reachable"; return 1; }
  rest=$(pick_files "$1" "$4" "$5" $mode $amount $free) || { WHY="could not choose files"; return 1; }
  log "$1: new on NAS: ${rest%%$TAB*} files, $(( ${rest##*$TAB} / 1048576 )) MB; this batch: $(db "select count(*)||' files, '||(ifnull(sum(size),0)/1048576)||' MB' from pick;") (limit $amount $mode)"
  kv_set "left_$1" "${rest%%$TAB*}"
  [ -n "$DRY" ] && { db "select mtime, size, src from pick order by rn;" > "../logs/dry_$1.tsv"; return 0; }
  copy_picked "$1" "$2" "$3" || return 1
  log "$1: copied $COPIED"
  kv_set "left_$1" $(( ${rest%%$TAB*} - COPIED ))
  wait_uploads "$1" "$2" $((UPLOAD_HOURS * 60)) || return 2
  [ "$WAITING" -eq 0 ] || WHY="$WAITING files continue uploading next time"
  return 0
}
