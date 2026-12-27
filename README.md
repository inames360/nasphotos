# nasphotos

A root module for an old Android phone that sits on its charger. Every evening it copies new photos from a NAS to the phone, lets Google Photos back them up, and deletes the phone copies once Google has them. It works for several people, each with their own Android user ("second space") and Google account. No PC is needed after the setup.

> **State: not finished.** The logic passes its simulated tests, and the read-only self-check runs on one phone (Xiaomi Mi 8, Android 10, MIUI 12, Magisk 31.1). It has not uploaded a real photo yet. Keep your originals.

## What it does

- Starts at a random time in a window you choose, once the screen has been off for a few minutes.
- Checks that the right Google account is signed in before it sends anything.
- Daily limit per account, switchable: **2–20 GB** or **200–2000 files**, fixed or random within a range.
- Remembers every file, so a power cut or reboot does not send photos twice.
- Optional storage guard: stops and notifies you as soon as an upload counts against your Google storage.
- Never writes to the NAS. Deletes only the copies it made in `DCIM/NASImport`.

## The app

A small app (Android 10+, English and Chinese, light and dark) shows what is going on and does the everyday things: progress per account, daily limit by size or number, upload now, pause, automatic on/off, NAS login, a full check and the log. It has no network access of its own beyond looking up the NAS name, and asks Magisk for root the first time. Everything also works without it.

## What it needs

| | |
|---|---|
| Phone | 64-bit ARM, Android 10 or newer, Wi-Fi, charger, no screen lock on the spaces used |
| Root | Magisk. KernelSU and APatch are supported in the code but untested |
| Google Photos | Signed in, backup on, `NASImport` folder included in the backup |
| NAS | Anything `rclone` can read. The login script covers SMB |
| PC, for the setup | Windows, PowerShell 7.4+, `adb` |

Android 11 and newer, and other Google Photos versions, are **untested**. Run `nasphotos doctor` first: it changes nothing and tells you what does not fit. If Google Photos stores its data differently, the module refuses to run instead of guessing.

## Setup

1. Build the module: `./get_tools.ps1`, then `./build.ps1`. Install `build/nasphotos-module.zip` in the Magisk app and reboot. For the app: `./build_app.ps1` (needs the Android SDK and a JDK), then install `build/nasphotos-app-*.apk`, open it and allow root.
2. On the phone, as root, add one line per person to `/data/adb/nasphotos/accounts.conf`:

   ```
   name|Android user|NAS share/folder|oldest year|start with photos from|fingerprint file
   anna|0|homes/anna/Photos|2026|2026-01-01|anna.sha256
   ```

3. Create a **read-only** NAS user for these folders and enter it in the app under *More → NAS login*, or run `./set_nas_login.ps1 -Nas <name or IP>` on the PC. For other storage types, write a remote called `nas` into `/data/adb/nasphotos/rclone.conf`.
4. Confirm each Google account: `nasphotos trust anna`. Only a fingerprint is stored.
5. `nasphotos doctor`, then `nasphotos check` (lists what would be sent, in `/data/adb/nasphotos/logs`), then `nasphotos run 1gb anna`.
6. When that worked: `nasphotos enable`.

The command is `/data/adb/modules/nasphotos/nasphotos`, run as root.

## Commands

```
status                        state and last result
limit gb 6 12                 random 6–12 GB per account per day
limit files 500               500 files per account per day
limit toggle                  switch between the two, both keep their numbers
run 5gb anna                  one extra batch now (or 300files)
check | doctor                look only
pause | resume | enable | disable | log
```

The module's button in the Magisk app shows the state; volume up switches the limit mode, volume down uploads 2 GB per account.

## Settings

Put only the lines you want to change into `/data/adb/nasphotos/config.sh`. All settings and their standard values are in [config.default.sh](module/config.default.sh). The standard values are loaded first, so a config from an older version keeps working after an update. Wrong values are reported by `doctor`, and nothing is sent until they are fixed.

## Please note

- `rclone` only disguises the NAS password, it does not encrypt it. Anyone with root on the phone can read it, so use a login that can do nothing but read the photo folders.
- This module does not change what Google charges for. Tools that make a phone look like another model to get free storage are against Google's terms and can cost you the account; none is included here.
- Use it only with your own photos and accounts, or with the clear consent of the person they belong to.
- Google Photos should not be your only copy.
- This is an independent project. It is not made, approved or supported by Google, Synology, Xiaomi or Magisk; their names belong to their owners and are used only to say what it works with.

## Tests

`sh test/run_tests.sh` (Git Bash with `dash`, or Linux) runs the whole logic against a simulated phone, NAS and Google Photos. It needs `sqlite3` on the path or in `SQLITE_EXE`.

## License

[MIT](LICENSE). `rclone` (MIT) and SQLite (public domain) are downloaded by `get_tools.ps1` and are not part of this repository.
