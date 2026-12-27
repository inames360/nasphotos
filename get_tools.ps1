# Downloads rclone and builds sqlite3 for 64-bit ARM Android. Every download is checked against the hash its maker publishes.
$ErrorActionPreference = 'Stop'; $dl = "$PSScriptRoot\downloads"; $bin = "$PSScriptRoot\module\bin"; New-Item -ItemType Directory -Force $dl, $bin | Out-Null
function Get-Checked($url, $algorithm, $hash) {
  $f = "$dl\$(Split-Path $url -Leaf)"
  if (-not (Test-Path $f)) { curl.exe -fL --retry 3 -o $f $url; if ($LASTEXITCODE) { throw "download failed: $url" } }
  $h = if ($algorithm -eq 'SHA3-256') { [Convert]::ToHexString([Security.Cryptography.SHA3_256]::HashData([IO.File]::ReadAllBytes($f))) } else { (Get-FileHash $f -Algorithm $algorithm).Hash }
  if ($h -ne $hash) { throw "wrong hash, delete it and try again: $f" }
  $to = "$dl\$([IO.Path]::GetFileNameWithoutExtension($f))"; if (-not (Test-Path $to)) { Expand-Archive $f $to }; $to
}
$r = Get-Checked 'https://downloads.rclone.org/v1.76.1/rclone-v1.76.1-linux-arm64.zip' SHA256 '3eef4b7ed3f71f9d8c37ab63939caafb35f61441819bb91c53b4ce5c1181c698'
$s = Get-Checked 'https://sqlite.org/2026/sqlite-amalgamation-3550000.zip' SHA3-256 'd1ae05ff834bde94ce8d795034d3727ea12fae09711b96703539ba580b824214'
$z = Get-Checked 'https://ziglang.org/download/0.17.1/zig-x86_64-windows-0.17.1.zip' SHA256 'b03f477a1943673e02aca0f570e8030dffd536ce1f45cbc4d3326ec31159562e'
Copy-Item (Get-ChildItem $r -Recurse -File -Filter rclone | Select-Object -First 1).FullName "$bin\rclone" -Force
$src = (Get-ChildItem $s -Recurse -Filter shell.c | Select-Object -First 1).DirectoryName; $zig = (Get-ChildItem $z -Recurse -Filter zig.exe | Select-Object -First 1).FullName
& $zig cc -target aarch64-linux-musl -static -O2 -s -DSQLITE_THREADSAFE=0 -DSQLITE_OMIT_LOAD_EXTENSION -DSQLITE_ENABLE_FTS3 -DSQLITE_ENABLE_FTS4 -DSQLITE_ENABLE_FTS5 -DSQLITE_ENABLE_RTREE -DSQLITE_ENABLE_MATH_FUNCTIONS -o "$bin\sqlite3" "$src\shell.c" "$src\sqlite3.c"
if ($LASTEXITCODE) { throw 'building sqlite3 failed' }
Get-ChildItem $bin | Select-Object Name, Length
