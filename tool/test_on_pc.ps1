# Runs the whole ojTracker app in a virtual Android phone on this PC.
#
#   powershell -ExecutionPolicy Bypass -File tool\test_on_pc.ps1
#
# While it runs, every PDF or Word file you export in the virtual phone is
# copied to build\pc_exports and opened here. Press Ctrl+C to stop watching.
#
#   -SkipBuild   start faster by reusing the app from the last run
#   -NoOpen      copy exported files without opening them

param(
  [switch]$SkipBuild,
  [switch]$NoOpen
)

$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$package = 'com.personal.ojt.ojt_tracker'
$avd = 'OJT_Phone'
$apk = Join-Path $project 'build\app\outputs\flutter-apk\app-debug.apk'
$exports = Join-Path $project 'build\pc_exports'

$sdkLine = Get-Content (Join-Path $project 'android\local.properties') |
  Where-Object { $_ -like 'sdk.dir=*' } | Select-Object -First 1
$sdk = ($sdkLine -replace '^sdk\.dir=', '') -replace '\\\\', '\' -replace '\\:', ':'
$adb = Join-Path $sdk 'platform-tools\adb.exe'
$emulator = Join-Path $sdk 'emulator\emulator.exe'

function Invoke-Adb {
  # Hides adb's "device offline" chatter while the phone is starting.
  $ErrorActionPreference = 'SilentlyContinue'
  & $adb @args 2>$null
}

function Get-Phone {
  # Only ever talks to this virtual phone, never to a real one plugged in.
  foreach ($line in (Invoke-Adb devices)) {
    if ($line -match '^(emulator-\d+)\s+device') {
      $serial = $Matches[1]
      $name = (Invoke-Adb -s $serial emu avd name | Select-Object -First 1)
      if ("$name".Trim() -eq $avd) { return $serial }
    }
  }
  return $null
}

if (-not ((& $emulator -list-avds) -contains $avd)) {
  throw "The virtual phone '$avd' is missing. Create it again in Android Studio (Device Manager) with that name."
}

if (-not $SkipBuild -or -not (Test-Path $apk)) {
  Write-Host 'Building the app (the first time takes a few minutes)...'
  # Lets the build helper quit soon after, to leave memory for the phone.
  $env:GRADLE_OPTS = "$env:GRADLE_OPTS -Dorg.gradle.daemon.idletimeout=30000".Trim()
  Push-Location $project
  try { & flutter build apk --debug --target-platform android-x64 } finally { Pop-Location }
  if ($LASTEXITCODE -ne 0) { throw 'The app did not build. See the messages above.' }
}

$phone = Get-Phone
if (-not $phone) {
  Write-Host 'Starting the virtual phone...'
  Start-Process -FilePath $emulator -ArgumentList '-avd', $avd, '-no-boot-anim', '-timezone', 'Asia/Manila'
  $deadline = (Get-Date).AddMinutes(6)
  while (-not $phone) {
    if ((Get-Date) -gt $deadline) { throw 'The virtual phone did not start in time.' }
    Start-Sleep -Seconds 2
    $phone = Get-Phone
  }
  while ("$(Invoke-Adb -s $phone shell getprop sys.boot_completed)".Trim() -ne '1') {
    if ((Get-Date) -gt $deadline) { throw 'The virtual phone did not finish starting in time.' }
    Start-Sleep -Seconds 2
  }
}

Write-Host 'Installing and opening ojTracker...'
Invoke-Adb -s $phone install -r $apk | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'The app could not be installed on the virtual phone.' }
Invoke-Adb -s $phone shell monkey -p $package -c android.intent.category.LAUNCHER 1 | Out-Null

function Get-ExportedFiles {
  # "time:size:path" for each exported file in the app's own folder.
  $found = @{}
  $list = Invoke-Adb -s $phone shell "run-as $package sh -c 'stat -c %Y:%s:%n cache/*.pdf cache/*.docx'"
  foreach ($line in $list) {
    $parts = "$line".Trim() -split ':', 3
    if ($parts.Count -eq 3) { $found[$parts[2]] = "$($parts[0]):$($parts[1])" }
  }
  return $found
}

function Copy-FromPhone($path, $target) {
  # Streams raw bytes; PowerShell's own ">" would corrupt PDF and Word files.
  $info = New-Object Diagnostics.ProcessStartInfo
  $info.FileName = $adb
  $info.Arguments = "-s $phone exec-out `"run-as $package cat '$path'`""
  $info.UseShellExecute = $false
  $info.RedirectStandardOutput = $true
  $process = [Diagnostics.Process]::Start($info)
  $file = [IO.File]::Create($target)
  try { $process.StandardOutput.BaseStream.CopyTo($file) } finally { $file.Close() }
  $process.WaitForExit()
}

New-Item -ItemType Directory -Force $exports | Out-Null
$done = Get-ExportedFiles
$pending = @{}
Write-Host ''
Write-Host 'Ready. Use the app in the virtual phone window.'
Write-Host "Exported PDF and Word files will show up in $exports"
Write-Host 'Press Ctrl+C here to stop.'

while (Get-Phone) {
  Start-Sleep -Seconds 2
  $now = Get-ExportedFiles
  foreach ($path in $now.Keys) {
    if ($done[$path] -eq $now[$path]) { continue }
    # Copy only once the file has stopped changing.
    if ($pending[$path] -ne $now[$path]) { $pending[$path] = $now[$path]; continue }
    $name = Split-Path -Leaf $path
    $target = Join-Path $exports ('{0}_{1}{2}' -f
      [IO.Path]::GetFileNameWithoutExtension($name),
      (Get-Date -Format 'HHmmss'),
      [IO.Path]::GetExtension($name))
    Copy-FromPhone $path $target
    $done[$path] = $now[$path]
    Write-Host "Exported: $target"
    if (-not $NoOpen) { Invoke-Item $target }
  }
}
Write-Host 'The virtual phone was closed.'
