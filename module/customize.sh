[ "$ARCH" = arm64 ] || abort "This module needs a 64-bit ARM phone (this one: $ARCH)"
[ "$API" -ge 29 ] || abort "This module needs Android 10 or newer"
[ "$API" = 29 ] || ui_print "Note: only tested on Android 10. Run 'nasphotos doctor' before the first upload."
D=/data/adb/nasphotos; mkdir -p $D/accounts $D/logs; chmod 700 $D
[ -f $D/config.sh ] || cp "$MODPATH/config.sample.sh" $D/config.sh
[ -f $D/accounts.conf ] || cp "$MODPATH/accounts.sample.conf" $D/accounts.conf
set_perm_recursive "$MODPATH" 0 0 0755 0644
for f in nasphotos service.sh action.sh setlogin.sh bin/rclone bin/sqlite3; do [ -f "$MODPATH/$f" ] && set_perm "$MODPATH/$f" 0 0 0755; done
ui_print "Installed. The daily run is off until you enable it."
