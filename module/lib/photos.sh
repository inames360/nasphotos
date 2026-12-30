# What Google Photos says about our files, from a copy of its database.
accounts_of() {       # reads "dumpsys account", prints the Google accounts of user $1
  tr -d '\r' | awk -v u="$1" '
    /User UserInfo[{]/ { on = index($0, "User UserInfo{" u ":") > 0; blk = 0 }
    on && /Accounts: [0-9]+/ { blk = 1; next }
    on && blk && /^[ \t]*$/ { blk = 0 }
    on && blk' | sed -n 's/.*Account {name=\(.*\), type=com\.google}.*/\1/p' | tr 'A-Z' 'a-z' | sort -u
}
rm_copy() {           # the only place that deletes photos: one plain file name inside NASImport
  local d; d=$(media_dir "$1")
  case "$d" in */DCIM/NASImport) ;; *) return 1;; esac
  case "$2" in ''|.|..|*/*) return 1;; esac
  rm -f "${d:?}/${2:?}"
}
photos_snapshot() {
  local i=0 bad
  while [ $i -lt 6 ]; do
    bad="no copy"
    if photos_db_copy "$1"; then
      # a damaged full-text SEARCH index inside the app's own DB is harmless here
      bad=$(echo 'pragma quick_check;' | "$SQLITE" -batch gp/gphotos0.db 2>&1 | tr -d '\r' | grep -v -e '^-- ' -e '^ok' -e '^malformed inverted index for FTS. table main\.search_' | head -1)
      [ -z "$bad" ] && [ "$(echo 'select count(*)>0 from remote_media;' | "$SQLITE" -batch gp/gphotos0.db 2>/dev/null | tr -d '\r')" = 1 ] && return 0
    fi
    i=$((i + 1)); sleep 10
  done
  log "cannot read the Google Photos database: $bad"; return 1
}
waiting() { db "select count(*) from files where account='$1' and status in ('on_phone','uploaded');"; }

# Marks uploaded files, deletes their phone copies. Sets WAITING. Returns 1 on error, 2 if Google charged storage.
check_uploads() {     # $1 account, $2 user
  local n=0 name charged
  photos_snapshot "$2" || return 1
  photos_columns || return 1
  charged=$(db "attach 'gp/gphotos0.db' as g;
    create temp table hit as select l.filename n, max(ifnull(r.quota_charged_bytes,0)) q,
        max(case when r.quota_charged_bytes>0 then r.server_creation_timestamp/1000 else 0 end) t
      from g.local_media l join g.remote_media r on r.dedup_key=l.dedup_key
      where l.filepath like '%/DCIM/NASImport/%' group by 1;
    create temp table ref as select filename n from g.local_media
      where filepath like '%/DCIM/NASImport/%' and $PERM_FAILED;
    -- CHARGED = this upload uses storage; an older item that was charged back then does not count
    update files set status='uploaded', note=(select case when q=0 then '' when t>=files.pushed-3600 then 'CHARGED' else 'was already there, charged before' end from hit where n=files.name)
      where account='$1' and status='on_phone' and name in (select n from hit);
    update files set status='refused', done=strftime('%s','now')+0
      where account='$1' and status='on_phone' and name in (select n from ref);
    -- Google Photos was seen to never send some clips under a second: give up on them when everything else is done and uploads do work
    create temp table short as select filename n from g.local_media where filepath like '%/DCIM/NASImport/%' and $SHORT_CLIP;
    update files set status='refused', note='too short', done=strftime('%s','now')+0
      where account='$1' and status='on_phone' and pushed<=$(now_s)-3600 and name in (select n from short)
        and not exists (select 1 from files f where f.account='$1' and f.status='on_phone' and f.name not in (select n from short))
        and exists (select 1 from files f where f.account='$1' and (f.status='uploaded' or (f.status='cleaned' and f.done>=files.pushed)));
    select count(*) from files where account='$1' and note='CHARGED' and status='uploaded';") || return 1
  db "select src from files where account='$1' and status='refused' and note='too short';" > short.txt || return 1
  while IFS= read -r name; do log "$1: not taken by Google Photos, shorter than a second: $name"; done < short.txt
  # phone copies of finished files
  db "select name from files where account='$1' and (status='uploaded' or (status='refused' and ifnull(note,'')<>'removed'));" > clean.txt || return 1
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    rm_copy "$2" "$name" && scan_name "$2" "$name" </dev/null; n=$((n + 1))
  done < clean.txt
  db "update files set note='removed' where account='$1' and status='refused';
      update files set status='cleaned', done=strftime('%s','now')+0 where account='$1' and status='uploaded';" || return 1
  WAITING=$(waiting "$1")
  log "$1: finished $n, still waiting $WAITING"
  if [ "${charged:-0}" -gt 0 ] && [ "$STOP_IF_CHARGED" = 1 ]; then
    echo "Google charged storage for $charged new file(s), $(date '+%F %T')" > ../STOP
    log "ALERT $1: Google charged storage for $charged new file(s) - stopped"; return 2
  fi
  return 0
}
scan_name() {         # tells Android about a new or removed file; the address must be URL-safe
  scan_file "$1" "file:///storage/emulated/$1/DCIM/NASImport/$(printf '%s' "$2" | sed 's/%/%25/g; s/#/%23/g; s/?/%3F/g; s/ /%20/g')" "/storage/emulated/$1/DCIM/NASImport/$2"
}
scan_waiting() {
  local name; db "select name from files where account='$1' and status='on_phone';" > scan.txt
  while IFS= read -r name; do scan_name "$2" "$name" </dev/null; done < scan.txt
}
photos_columns() {    # other versions of Google Photos may store things differently: check before relying on it
  local c n; c=" $(echo "select m.name||'.'||p.name from sqlite_master m, pragma_table_info(m.name) p where m.name in ('local_media','remote_media');" | "$SQLITE" -batch gp/gphotos0.db 2>/dev/null | tr -d '\r' | tr '\n' ' ')"
  for n in local_media.dedup_key local_media.filename local_media.filepath remote_media.dedup_key remote_media.filename remote_media.size_bytes remote_media.quota_charged_bytes remote_media.server_creation_timestamp; do
    case "$c" in *" $n "*) ;; *) log "this version of Google Photos is not supported: $n not found in its database"; return 1;; esac
  done
  case "$c" in *" local_media.has_upload_permanently_failed "*) PERM_FAILED='has_upload_permanently_failed=1';; *) PERM_FAILED='0';; esac
  case "$c" in *" local_media.duration "*) SHORT_CLIP='duration between 1 and 999';; *) SHORT_CLIP='0';; esac
}
