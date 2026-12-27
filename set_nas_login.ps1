# Asks for a read-only NAS login (SMB) and stores it on the phone. The password is not shown, logged or kept on this PC.
param([Parameter(Mandatory)][string]$Nas, [string]$Adb = 'adb')      # NAS name or IP address
$ip = ([Net.Dns]::GetHostAddresses($Nas) | Where-Object AddressFamily -eq InterNetwork | Select-Object -First 1).IPAddressToString
if (-not $ip) { throw "$Nas was not found on the network" }
$user = Read-Host 'NAS read-only user name'
$pass = Read-Host 'NAS password' -AsSecureString
"$ip`n$user`n$([Net.NetworkCredential]::new('', $pass).Password)" | & $Adb shell "su -c 'sh /data/adb/modules/nasphotos/setlogin.sh'"
