# Silent install -> check files and shortcut -> silent uninstall -> check removal.
# Usage: ./test-installer.ps1 -Setup <KhmerCalendar-windows-x64-setup.exe | -universal-setup.exe>
param([Parameter(Mandatory = $true)][string]$Setup)
$ErrorActionPreference = 'Stop'
try {
$dir = Join-Path $env:RUNNER_TEMP 'kc-install-test'
if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }
$log = Join-Path $env:RUNNER_TEMP 'kc-setup.log'

$p = Start-Process $Setup -ArgumentList "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/CURRENTUSER", "/DIR=`"$dir`"", "/LOG=`"$log`"" -Wait -PassThru
if ($p.ExitCode -ne 0) { Get-Content $log -Tail 40; throw "setup exited with $($p.ExitCode)" }
$problems = @()
foreach ($f in 'khmer_calendar.exe', 'flutter_windows.dll', 'msvcp140.dll', 'vcruntime140_1.dll', 'data\app.so', 'uninstall.exe') {
  if (-not (Test-Path (Join-Path $dir $f))) { $problems += "after install, missing: $f" }
}
$pol = Join-Path $dir 'Privacy Policy.url'
if (-not (Test-Path $pol)) { $problems += "Privacy Policy link missing after install" }
elseif ((Get-Content $pol -Raw) -notmatch 'PRIVACY\.md') { $problems += "Privacy Policy link has the wrong URL" }
$lnk = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Khmer Calendar\Khmer Calendar.lnk'
if (-not (Test-Path $lnk)) { $problems += "Start menu shortcut missing" }
Write-Host "installed files: $((Get-ChildItem $dir -Recurse -File).Count)"

foreach ($f in 'unins000.exe', 'uninstall-guard.ps1') {
  if (Test-Path (Join-Path $dir $f)) { $problems += "after install, should not exist: $f" }
}

# Registry entries the app writes while it runs: the uninstaller must remove them too.
$seeded = 'HKCU:\Software\Classes\AppUserModelId\MounSokdara.KhmerCalendar',
  'HKCU:\Software\Classes\CLSID\{c4e8f1a2-9b7d-4c3e-8f16-2a91d05b6e44}',
  'HKCU:\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\MounSokdara.KhmerCalendar'
foreach ($k in $seeded) { New-Item -Path $k -Force | Out-Null }

# A program still running from the install folder (like the app's hidden background helper) must not block the uninstall.
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
if (-not (Test-Path $runKey)) { New-Item -Path $runKey -Force | Out-Null }
New-ItemProperty -Path $runKey -Name 'KhmerCalendar' -Value "`"$dir\khmer_calendar.exe`" --autostart" -PropertyType String -Force | Out-Null
$helper = Join-Path $dir 'khmer-calendar-bg.exe'
Copy-Item (Join-Path $env:SystemRoot 'System32\ping.exe') $helper -Force
$locker = Start-Process $helper -ArgumentList '-t', '127.0.0.1' -WindowStyle Hidden -PassThru
Start-Sleep -Seconds 2
if ($locker.HasExited) { $problems += "test helper did not start" }

# User data the app would have written; /DELETEUSERDATA must remove it.
$userData = Join-Path $env:APPDATA 'mounsokdara\khmer_calendar'
New-Item -ItemType Directory -Force $userData | Out-Null
Set-Content (Join-Path $userData 'shared_preferences.json') '{}'

$u = Start-Process (Join-Path $dir 'uninstall.exe') -ArgumentList "/VERYSILENT", "/DELETEUSERDATA" -Wait -PassThru
if ($u.ExitCode -ne 0) { $problems += "uninstaller exited with $($u.ExitCode)" }
# The work goes on in a scheduled task: wait for the folder to disappear.
for ($i = 0; $i -lt 90 -and (Test-Path $dir); $i++) { Start-Sleep -Seconds 1 }
Start-Sleep -Seconds 5
$ulog = Join-Path $env:TEMP 'khmer_calendar_uninstall.log'
if (Test-Path $ulog) { Write-Host "::notice title=Uninstall log::$((Get-Content $ulog -Tail 15) -join '%0A')" }
if (Test-Path $dir) { $problems += "uninstall left the app folder: $((Get-ChildItem $dir -Recurse -File).Name -join ', ')" }
if (Get-ScheduledTask -TaskName 'KhmerCalendarUninstall' -ErrorAction SilentlyContinue) { $problems += "uninstall left its scheduled task" }
if (Test-Path (Join-Path $dir 'khmer_calendar.exe')) { $problems += "uninstall left khmer_calendar.exe behind" }
if (Test-Path $lnk) { $problems += "uninstall left the Start menu shortcut" }
if (Test-Path $pol) { $problems += "uninstall left the Privacy Policy link" }

if (-not $locker.HasExited) { Start-Sleep -Seconds 2 }
if (-not $locker.HasExited) { $problems += "uninstall did not close the running program"; Stop-Process -Id $locker.Id -Force -ErrorAction SilentlyContinue }
if (Test-Path $helper) { $problems += "uninstall left a program that was running" }
if (Test-Path $userData) { $problems += "uninstall with /DELETEUSERDATA left the user data" }
if (Get-ItemProperty -Path $runKey -Name 'KhmerCalendar' -ErrorAction SilentlyContinue) { $problems += "uninstall left the autostart entry" }

foreach ($k in $seeded) { if (Test-Path -LiteralPath $k) { $problems += "uninstall left registry key $k" } }
# Run again with nothing left: it must report "already uninstalled" and delete nothing around it.
$empty = Join-Path $env:RUNNER_TEMP 'kc-again'
New-Item -ItemType Directory -Force $empty | Out-Null
Set-Content (Join-Path $empty 'keep.dll') 'not ours'
Copy-Item (Join-Path (Split-Path $Setup -Parent) '..\uninstaller-out\uninstall.exe') $empty
$a = Start-Process (Join-Path $empty 'uninstall.exe') -ArgumentList '/VERYSILENT' -Wait -PassThru
if ($a.ExitCode -ne 0) { $problems += "second uninstall exited with $($a.ExitCode)" }
if (((Get-Content $ulog -Tail 3) -join ' ') -notmatch 'already uninstalled') { $problems += "second uninstall did not say already uninstalled" }
if (-not (Test-Path (Join-Path $empty 'keep.dll'))) { $problems += "second uninstall deleted a file that is not ours" }

$msg = if ($problems) { "FAILED: " + ($problems -join "; ") } else { "install, shortcut and uninstall all OK" }
Write-Host "::notice title=Installer test::$msg"
if ($problems) { throw ($problems -join "; ") }
Write-Host "OK: $msg"
} catch {
  Write-Host "::error title=Installer test::$($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"
  throw
}
