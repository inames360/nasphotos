# Builds the phone app without Gradle. Needs the Android SDK (build-tools and one platform) and a JDK 17+, for example Android Studio's.
# The signing key is created on the first build and stays in signing\ on this PC. Keep it: updates must be signed with the same key.
param([string]$Sdk = $(if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { "$env:LOCALAPPDATA\Android\Sdk" }),
      [string]$Jdk = $(if ($env:JAVA_HOME) { $env:JAVA_HOME } else { "$env:ProgramFiles\Android\Android Studio\jbr" }))
$ErrorActionPreference = 'Stop'
$tools = (Get-ChildItem "$Sdk\build-tools" -Directory | Sort-Object { [version]($_.Name -replace '[^\d.].*') } | Select-Object -Last 1).FullName
$jar = "$Sdk\platforms\android-35\android.jar"
if (-not (Test-Path $jar)) { $jar = (Get-ChildItem "$Sdk\platforms\*\android.jar" | Sort-Object FullName | Select-Object -Last 1).FullName }
$app = "$PSScriptRoot\app"; $build = "$PSScriptRoot\build"; $out = "$build\app"; $key = "$PSScriptRoot\signing\key.p12"; $pw = "$PSScriptRoot\signing\password.txt"
$env:JAVA_HOME = $Jdk; $env:Path = "$Jdk\bin;$env:Path"
function Run([string]$what) { if ($LASTEXITCODE) { throw "$what failed" } }
if (Test-Path $out) { Remove-Item -LiteralPath $out -Recurse }
New-Item -ItemType Directory -Force "$out\gen", "$out\classes" | Out-Null
$prop = Get-Content "$PSScriptRoot\module\module.prop"; $name = ($prop -match '^version=')[0].Substring(9); $code = ($prop -match '^versionCode=')[0].Substring(12)

& "$tools\aapt2.exe" compile --dir "$app\res" -o "$out\res.zip"; Run 'aapt2 compile'
& "$tools\aapt2.exe" link -o "$out\app.apk" -I $jar --manifest "$app\AndroidManifest.xml" --java "$out\gen" --min-sdk-version 29 --target-sdk-version 34 --version-code $code --version-name $name "$out\res.zip"; Run 'aapt2 link'
$src = @(Get-ChildItem "$app\src", "$out\gen" -Recurse -Filter *.java | ForEach-Object FullName)
& "$Jdk\bin\javac.exe" -encoding UTF-8 -source 17 -target 17 -Xlint:-options -classpath $jar -d "$out\classes" $src; Run 'javac'
& "$tools\d8.bat" --release --min-api 29 --lib $jar --output $out @(Get-ChildItem "$out\classes" -Recurse -Filter *.class | ForEach-Object FullName); Run 'd8'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$z = [IO.Compression.ZipFile]::Open("$out\app.apk", 'Update'); [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, "$out\classes.dex", 'classes.dex'); $z.Dispose()
if (-not (Test-Path $key)) {
  New-Item -ItemType Directory -Force (Split-Path $key) | Out-Null
  [IO.File]::WriteAllText($pw, [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(16)))
  & "$Jdk\bin\keytool.exe" -genkeypair -keystore $key -storetype PKCS12 -storepass:file $pw -alias app -keyalg RSA -keysize 3072 -validity 20000 -dname 'CN=nasphotos'; Run 'keytool'
}
& "$tools\zipalign.exe" -f 4 "$out\app.apk" "$out\aligned.apk"; Run 'zipalign'
& "$tools\apksigner.bat" sign --ks $key --ks-pass "file:$pw" --out "$build\nasphotos-app-$name.apk" "$out\aligned.apk"; Run 'apksigner'
& "$tools\apksigner.bat" verify "$build\nasphotos-app-$name.apk"; Run 'signature check'
Get-Item "$build\nasphotos-app-$name.apk" | Select-Object Name, Length
