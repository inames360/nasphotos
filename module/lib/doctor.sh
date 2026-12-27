# Checks whether this phone, this Android and this Google Photos can work with the module. Changes nothing, switches nothing.
bad=0
say() { if [ "$1" = 0 ]; then echo "ok       $2"; else echo "PROBLEM  $2"; bad=1; fi; }
why=$(config_problem); [ -z "$why" ]; say $? "settings${why:+: $why}"
"$SQLITE" --version >/dev/null 2>&1; say $? "sqlite3 starts"
"$RCLONE" version >/dev/null 2>&1; say $? "rclone starts"
why=$(health); say $? "phone state${why:+: $why}"
[ -f ../rclone.conf ]; say $? "NAS login is stored"
is_num "$(cur_user)"; say $? "current space can be read ($(cur_user))"
tr -d '\r' < ../accounts.conf > doctor.tsv
while IFS='|' read -r name user folder year from hash <&3; do
  case "$name" in ''|'#'*) continue;; esac
  nas lsf --max-depth 1 "nas:$folder" >/dev/null; say $? "$name: NAS folder can be read"
  if unlocked "$user"; then
    account_ok "$user" "$hash"; say $? "$name: the confirmed Google account is signed in"
    photos_db_copy "$user" && photos_columns; say $? "$name: this version of Google Photos can be checked"
  else echo "skipped  $name: space $user is not open; open it once and run doctor again"; fi
done 3< doctor.tsv
[ $bad = 0 ] && echo "No problems found" || echo "Fix the problems above first"
