#!/system/bin/sh
# Stores the NAS login. Reads three lines from the PC script: NAS address, user name, password. Nothing is shown or logged.
umask 077; M=${0%/*}; D=/data/adb/nasphotos
IFS= read -r host; IFS= read -r user; IFS= read -r pass
cr=$(printf '\r'); host=${host%"$cr"}; user=${user%"$cr"}; pass=${pass%"$cr"}
[ -n "$host" ] && [ -n "$user" ] && [ -n "$pass" ] || { echo "empty input, nothing saved"; exit 1; }
p=$(printf '%s\n' "$pass" | "$M/bin/rclone" obscure - 2>/dev/null); [ -n "$p" ] || { echo "could not store the password"; exit 1; }
printf '[nas]\ntype = smb\nhost = %s\nuser = %s\npass = %s\n' "$host" "$user" "$p" > $D/rclone.new && mv $D/rclone.new $D/rclone.conf || { echo "could not store the password"; exit 1; }
echo saved; rm -f $D/nas_error
while IFS='|' read -r name x folder y; do
  case "$name" in ''|'#'*) continue;; esac
  RCLONE_CONFIG=$D/rclone.conf "$M/bin/rclone" --contimeout 20s --retries 1 lsf --max-depth 1 "nas:$folder" </dev/null >/dev/null 2>&1 && echo "$name: folder can be read" || { echo "$name: CANNOT read the folder"; echo "$folder" > $D/nas_error; }
done < $D/accounts.conf