# Packs the Magisk module. It contains no password, account name or photo list.
$ErrorActionPreference = 'Stop'; Add-Type -AssemblyName System.IO.Compression
$m = "$PSScriptRoot\module"; $zip = "$PSScriptRoot\build\nasphotos-module.zip"; New-Item -ItemType Directory -Force "$PSScriptRoot\build" | Out-Null
foreach ($f in 'bin\rclone', 'bin\sqlite3') { if (-not (Test-Path "$m\$f")) { throw "missing $f" } }
if (Test-Path $zip) { Remove-Item -LiteralPath $zip }
$fs = [IO.File]::Create($zip); $za = [IO.Compression.ZipArchive]::new($fs, 'Create')
function Add($name, [byte[]]$b) { $s = $za.CreateEntry($name).Open(); $s.Write($b, 0, $b.Length); $s.Dispose() }
foreach ($f in Get-ChildItem $m -Recurse -File) {
  $b = [IO.File]::ReadAllBytes($f.FullName); $n = $f.FullName.Substring($m.Length + 1).Replace('\', '/')
  if ($n -notlike 'bin/*' -and $b -contains 13) { throw "$n has Windows line ends" }
  Add $n $b
}
$ub = "#!/sbin/sh`numask 022`nui_print() { echo `"`$1`"; }`nOUTFD=`$2`nZIPFILE=`$3`nmount /data 2>/dev/null`n[ -f /data/adb/magisk/util_functions.sh ] || { ui_print 'Magisk is required'; exit 1; }`n. /data/adb/magisk/util_functions.sh`ninstall_module`nexit 0`n"
Add 'META-INF/com/google/android/update-binary' ([Text.Encoding]::ASCII.GetBytes($ub)); Add 'META-INF/com/google/android/updater-script' ([Text.Encoding]::ASCII.GetBytes("#MAGISK`n"))
$za.Dispose(); $fs.Dispose()
$z = [IO.Compression.ZipFile]::OpenRead($zip); $z.Entries | ForEach-Object { "{0,10}  {1}" -f $_.Length, $_.FullName }; $z.Dispose()
"$zip  $([math]::Round((Get-Item $zip).Length/1MB,1)) MB  SHA256 $((Get-FileHash $zip).Hash)"