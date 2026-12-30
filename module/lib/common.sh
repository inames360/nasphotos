# Shared helpers: settings, state database, log, limits. POSIX sh (Magisk busybox ash).
NP_MOD=${NP_MOD:-/data/adb/modules/nasphotos}
NP_DATA=${NP_DATA:-/data/adb/nasphotos}
SQLITE=${SQLITE:-$NP_MOD/bin/sqlite3}
RCLONE=${RCLONE:-$NP_MOD/bin/rclone}
TAB=$(printf '\t')
umask 077
export HOME="$NP_DATA"      # not set when started at boot; sqlite3 then prints a warning that looks like an error
mkdir -p "$NP_DATA/work/gp" "$NP_DATA/logs"
cd "$NP_DATA/work" || exit 1          # all paths below are relative to here
. "$NP_MOD/config.default.sh"           # standard values first, so an older config.sh keeps working
[ -f ../config.sh ] && . ../config.sh

log() {
  echo "[$(date '+%F %T')] $*" >> ../logs/nasphotos.log
  [ -n "$NP_VERBOSE" ] && echo "$*"
  return 0
}
rotate_log() {
  [ -f ../logs/nasphotos.log ] && [ "$(wc -c < ../logs/nasphotos.log)" -gt 5000000 ] && mv ../logs/nasphotos.log ../logs/nasphotos.log.1
  return 0
}

# What a run is doing right now, for the app: account|step|number|of
STAGE_ACC=
stage() { [ -n "$DRY" ] || echo "$STAGE_ACC|$1|$2|$3" > ../stage; }

# ---- state database ----
db()  { printf '.timeout 10000\n%s\n' "$1" | "$SQLITE" -batch -bail -noheader -separator "$TAB" ../state.db; }
esc() { printf '%s' "$1" | sed "s/'/''/g"; }            # text for use between '...' in SQL
db_init() {
  db "create table if not exists files(
        account text, src text, name text, size integer, mtime text,
        status text,            -- copying, on_phone, uploaded, cleaned, refused
        pushed integer, done integer, note text, primary key(account, src));
      create index if not exists files_status on files(account, status);
      create table if not exists kv(k text primary key, v text);"
}
kv_get() { db "select v from kv where k='$(esc "$1")';"; }
kv_set() { db "insert or replace into kv values('$(esc "$1")','$(esc "$2")');"; }

rand_between() {      # whole number from $1 to $2, both included
  local r; r=$(od -An -N4 -tu4 /dev/urandom | tr -d ' \n')
  echo $(( $1 + r % ($2 - $1 + 1) ))
}
is_num() { case "$1" in ''|*[!0-9]*) return 1;; esac; }
to_min() {            # 19:30 -> 1170
  local h=${1%%:*} m=${1##*:}; h=${h#0}; m=${m#0}; echo $(( ${h:-0} * 60 + ${m:-0} ))
}
now_s()   { date +%s; }
now_min() { to_min "$(date +%H:%M)"; }

# ---- daily limit: a switch between "number of files" and "GB" ----
limit_range() { case "$1" in files) echo 200 2000;; gb) echo 2 20;; *) return 1;; esac; }
limit_load() {        # sets LIMIT_MODE LIMIT_MIN LIMIT_MAX
  LIMIT_MODE=$(kv_get limit_mode); LIMIT_MODE=${LIMIT_MODE:-gb}
  LIMIT_MIN=$(kv_get "limit_${LIMIT_MODE}_min"); LIMIT_MAX=$(kv_get "limit_${LIMIT_MODE}_max")
  if [ "$LIMIT_MODE" = files ]; then LIMIT_MIN=${LIMIT_MIN:-500}; LIMIT_MAX=${LIMIT_MAX:-1000}
  else LIMIT_MIN=${LIMIT_MIN:-6}; LIMIT_MAX=${LIMIT_MAX:-12}; fi
}
limit_text() {
  limit_load; local u=files; [ "$LIMIT_MODE" = gb ] && u=GB
  if [ "$LIMIT_MIN" = "$LIMIT_MAX" ]; then echo "$LIMIT_MAX $u per account per day"
  else echo "$LIMIT_MIN-$LIMIT_MAX $u per account per day (random)"; fi
}
limit_set() {         # limit_set gb|files [min [max]]   without numbers: only switch the mode
  local lo hi; set -- "$1" "$2" "${3:-$2}"
  lo=$(limit_range "$1") || { echo "use: limit gb 2-20  or  limit files 200-2000"; return 1; }
  hi=${lo#* }; lo=${lo% *}
  if [ -n "$2" ]; then
    is_num "$2" && is_num "$3" && [ "$2" -ge "$lo" ] && [ "$3" -le "$hi" ] && [ "$2" -le "$3" ] ||
      { echo "limit $1 must be whole numbers from $lo to $hi"; return 1; }
    kv_set "limit_$1_min" "$2"; kv_set "limit_$1_max" "$3"
  fi
  kv_set limit_mode "$1"
}
limit_toggle() { limit_load; if [ "$LIMIT_MODE" = gb ]; then limit_set files; else limit_set gb; fi; }
limit_today() {       # $1 account, $2 day: today's amount (MB or files); kept, so a restart does not draw again
  local k v; limit_load; k="target_$1"
  v=$(kv_get "$k")
  case "$v" in "$2 $LIMIT_MODE $LIMIT_MIN $LIMIT_MAX "*) echo "${v##* }"; return;; esac
  if [ "$LIMIT_MODE" = gb ]; then v=$(rand_between $((LIMIT_MIN * 1024)) $((LIMIT_MAX * 1024)))
  else v=$(rand_between "$LIMIT_MIN" "$LIMIT_MAX"); fi
  kv_set "$k" "$2 $LIMIT_MODE $LIMIT_MIN $LIMIT_MAX $v"; echo "$v"
}

# ---- checks of config.sh and accounts.conf: prints the first problem, nothing when all is well ----
is_time() { case "$1" in [01][0-9]:[0-5][0-9]|2[0-3]:[0-5][0-9]) return 0;; esac; return 1; }
config_problem() {
  local v x n=0 seen=' ' name user folder year from hash rest
  for v in START_FROM START_TO GIVE_UP; do eval "x=\$$v"; is_time "$x" || { echo "config.sh: $v must look like 19:30"; return; }; done
  for v in IDLE_MIN IDLE_WAIT_MIN CHECK_MIN UPLOAD_HOURS KEEP_FREE_GB MIN_BATTERY MAX_TEMP MAIN_USER STOP_IF_CHARGED SAFE_PARSER WIFI_RESTART_MIN; do
    eval "x=\$$v"; is_num "$x" || { echo "config.sh: $v must be a whole number"; return; }
  done
  [ "$CHECK_MIN" -ge 1 ] && [ "$UPLOAD_HOURS" -ge 1 ] || { echo "config.sh: CHECK_MIN and UPLOAD_HOURS must be at least 1"; return; }
  [ "$(to_min "$START_FROM")" -le "$(to_min "$START_TO")" ] && [ "$(to_min "$START_TO")" -lt "$(to_min "$GIVE_UP")" ] ||
    { echo "config.sh: START_FROM, START_TO and GIVE_UP must be in this order, on the same day"; return; }
  [ -f ../accounts.conf ] || { echo "accounts.conf is missing"; return; }
  while IFS='|' read -r name user folder year from hash rest; do
    case "$name" in ''|'#'*) continue;; *[!A-Za-z0-9_-]*) echo "accounts.conf: name '$name' may only have letters, digits, - and _"; return;; esac
    case "$seen" in *" $name "*) echo "accounts.conf: $name is there twice"; return;; esac; seen="$seen$name "
    is_num "$user" || { echo "accounts.conf: $name: the Android user must be a number"; return; }
    [ -n "$folder" ] || { echo "accounts.conf: $name: folder is empty"; return; }
    is_num "$year" && [ "${#year}" = 4 ] || { echo "accounts.conf: $name: year must look like 2026"; return; }
    case "$from" in [12][0-9][0-9][0-9]-[01][0-9]-[0-3][0-9]) ;; *) echo "accounts.conf: $name: date must look like 2026-01-31"; return;; esac
    case "$hash" in ''|*[!A-Za-z0-9._-]*) echo "accounts.conf: $name: fingerprint file name is not valid"; return;; esac
    [ -s "../accounts/$hash" ] || { echo "$name: Google account not confirmed yet (nasphotos trust $name)"; return; }
    n=$((n + 1))
  done <<X
$(tr -d '\r' < ../accounts.conf)
X
  [ $n -gt 0 ] || echo "accounts.conf has no account"
}
account_field() {     # $1 account, $2 field number
  tr -d '\r' < ../accounts.conf | awk -F'|' -v n="$1" -v f="$2" '$1 == n { print $f }'
}
