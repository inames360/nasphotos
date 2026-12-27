# Asks for a read-only NAS login (SMB) and stores it on the phone. The password is not shown, logged or kept on this PC.
# Works right after the installation too, before the phone has been restarted.
param([Parameter(Mandatory)][string]$Nas, [string]$User, [string]$Adb = 'adb')      # NAS name or IP address
$ip = ([Net.Dns]::GetHostAddresses($Nas) | Where-Object AddressFamily -eq InterNetwork | Select-Object -First 1).IPAddressToString
if (-not $ip) { throw "$Nas was not found on the network" }
$dir = '/data/adb/modules_update/nasphotos', '/data/adb/modules/nasphotos' | Where-Object { (& $Adb shell "su -c 'ls $_/setlogin.sh 2>/dev/null'") } | Select-Object -First 1
if (-not $dir) { throw 'The module was not found. Is the phone connected and the module installed?' }
if (-not $User) { $User = Read-Host 'NAS read-only user name' }
$pass = Read-Host "NAS password for $User" -AsSecureString
"$ip`n$User`n$([Net.NetworkCredential]::new('', $pass).Password)" | & $Adb shell "su -c 'sh $dir/setlogin.sh'"
