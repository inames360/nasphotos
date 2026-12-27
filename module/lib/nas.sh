# Reading the NAS (never writes to it).
nas() { RCLONE_CONFIG=../rclone.conf TZ=UTC "$RCLONE" --contimeout 20s --timeout 120s --retries 2 --low-level-retries 5 "$@" 2>> ../logs/rclone.log; }
nas_look() {          # one look at a folder; remembers a failure for the app
  if nas lsf --max-depth 1 "nas:$1" >/dev/null </dev/null; then [ "$(cat ../nas_error 2>/dev/null)" != "$1" ] || rm -f ../nas_error; return 0; fi
  echo "$1" > ../nas_error; return 1
}
nas_ok() {
  local i=0
  while [ $i -lt 6 ]; do nas_look "$1" && return 0; i=$((i + 1)); sleep 20; done
  return 1
}
nas_list() {          # $1 folder -> list.tsv: time(UTC) <tab> size <tab> path
  nas lsf -R --files-only --format tsp --separator "$TAB" --exclude '@eaDir/**' --exclude '#recycle/**' --exclude '.@__thumb/**' "nas:$1" > list.tmp || return 1
  [ -s list.tmp ] || return 1
  mv list.tmp list.tsv
}
nas_copy() {          # $1 folder, $2 path, $3 user, $4 phone name, $5 expected size
  local i=1 to; to="$(media_dir "$3")/$4"
  while [ $i -le 3 ]; do
    if nas copyto "nas:$1/$2" "$to" && [ "$(stat -c %s "$to" 2>/dev/null)" = "$5" ]; then return 0; fi
    rm_copy "$3" "$4"; [ $i -lt 3 ] && { sleep $((i * 10)); nas_ok "$1" || return 1; }; i=$((i + 1))
  done
  return 1
}
