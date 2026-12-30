# Standard settings. Do not edit here: put only the lines you want to change into /data/adb/nasphotos/config.sh.
# New versions can add settings; an older config.sh keeps working, because these values are loaded first.
START_FROM=19:30     # the daily run starts at a random time between these two
START_TO=22:00
GIVE_UP=23:30        # if it could not start by then, skip the day and notify
IDLE_MIN=5           # screen must have been off this long before switching spaces
IDLE_WAIT_MIN=120    # how long to wait for that
CHECK_MIN=10         # how often to look for finished uploads
UPLOAD_HOURS=5       # how long to wait for uploads per account
KEEP_FREE_GB=10      # never fill the phone below this
MIN_BATTERY=20       # do not start below this; without a charger 50 is needed
MAX_TEMP=45          # do not start above this battery temperature (Celsius)
MAIN_USER=0          # Android user (space) to return to at the end
PHOTOS_PKG=com.google.android.apps.photos
REQUIRE_MODULE=      # id of a module that must be active before anything is uploaded; empty = no check
SAFE_PARSER=1        # Qualcomm phones: some iPhone files crash the maker's video reader, then nothing uploads. 1 = use Android's own reader once that happens, 2 = always from boot, 0 = never. Lasts until the next restart
WIFI_RESTART_MIN=0   # restart the phone when Wi-Fi is on but could not connect for this many minutes; only on the charger, screen off, no call, once a day. 0 = never. Not useful with a screen lock: photos stay locked after a restart
STOP_IF_CHARGED=0    # 1 = stop and notify as soon as a new upload counts against the Google storage; 0 = that is fine
