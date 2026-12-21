# Khmer Calendar uninstall helper. Installed next to the app and run by the uninstaller
# (installer/khmer_calendar.iss), never by hand.
#
#   -Mode confirm  Asks whether to delete the user data too.
#                  Exit 0 = uninstall, keep my data   20 = uninstall and delete my data   1 = cancel
#   -Mode guard    Finds other programs that keep files of the app folder open. If there are any it
#                  shows the "Uninstall Failed" dialog: Try again / Cancel / Force Close (with an
#                  optional "Force close as admin").
#                  Exit 0 = nothing blocks the uninstall any more   1 = the user cancelled
#   -Silent        No windows: force close what can be closed (no admin) and exit 0.
param(
  [Parameter(Mandatory = $true)][ValidateSet('confirm', 'guard')][string]$Mode,
  [Parameter(Mandatory = $true)][string]$AppDir,
  [switch]$Silent,
  [string]$AppName = 'Khmer Calendar'
)
$ErrorActionPreference = 'Stop'
# Exit codes 0 / 1 / 20 are real choices the installer understands (see header above).
# Anything else below (99) means this script itself broke before it could ask: log it
# so it is debuggable, and let the installer know to carry on rather than go silent.
trap {
  try {
    Add-Content -Path (Join-Path $env:TEMP 'khmer_calendar_uninstall_error.log') `
      -Value ("{0} [{1}] {2}" -f (Get-Date -Format o), $Mode, $_)
  } catch {}
  exit 99
}
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

function New-Button([string]$text, [int]$x, [int]$w = 100) {
  $b = New-Object System.Windows.Forms.Button
  $b.Text = $text; $b.Size = New-Object System.Drawing.Size($w, 30); $b.Location = New-Object System.Drawing.Point($x, 0)
  $b.Anchor = 'Bottom,Right'
  $b
}

function New-Dialog([string]$title, [string]$message, [int]$height) {
  $f = New-Object System.Windows.Forms.Form
  $f.Text = $title; $f.StartPosition = 'CenterScreen'; $f.TopMost = $true
  $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
  $f.ClientSize = New-Object System.Drawing.Size(520, $height)
  $f.Font = New-Object System.Drawing.Font('Segoe UI', 9)
  $l = New-Object System.Windows.Forms.Label
  $l.Text = $message; $l.AutoSize = $false
  $l.Location = New-Object System.Drawing.Point(16, 16); $l.Size = New-Object System.Drawing.Size(488, ($height - 110))
  $f.Controls.Add($l)
  $f
}

# ---------------------------------------------------------------- confirm: delete user data?
if ($Mode -eq 'confirm') {
  $f = New-Dialog "Uninstall $AppName" "This removes $AppName from this computer." 150
  $cb = New-Object System.Windows.Forms.CheckBox
  $cb.Text = 'Also delete my data (settings, reminders, events and saved sounds)'
  $cb.AutoSize = $true; $cb.Location = New-Object System.Drawing.Point(16, 62)
  $f.Controls.Add($cb)
  $ok = New-Button 'Uninstall' 296; $no = New-Button 'Cancel' 404
  $ok.Top = $no.Top = 108
  $ok.DialogResult = 'OK'; $no.DialogResult = 'Cancel'
  $f.Controls.AddRange(@($ok, $no)); $f.AcceptButton = $ok; $f.CancelButton = $no
  $r = $f.ShowDialog()
  if ($r -ne 'OK') { exit 1 }
  if ($cb.Checked) { exit 20 }
  exit 0
}

# ---------------------------------------------------------------- guard: programs using the app files
# Windows Restart Manager: the API the Windows installer uses to learn which programs have a file open.
$src = @'
using System; using System.Collections.Generic; using System.Diagnostics; using System.Runtime.InteropServices;
public static class KcLock {
  [StructLayout(LayoutKind.Sequential)] struct RM_UNIQUE_PROCESS { public int dwProcessId; public System.Runtime.InteropServices.ComTypes.FILETIME ProcessStartTime; }
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct RM_PROCESS_INFO {
    public RM_UNIQUE_PROCESS Process;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)] public string strAppName;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string strServiceShortName;
    public int ApplicationType; public uint AppStatus; public uint TSSessionId;
    [MarshalAs(UnmanagedType.Bool)] public bool bRestartable; }
  [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)] static extern int RmStartSession(out uint h, int flags, string key);
  [DllImport("rstrtmgr.dll")] static extern int RmEndSession(uint h);
  [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)] static extern int RmRegisterResources(uint h, uint nFiles, string[] files, uint nApps, RM_UNIQUE_PROCESS[] apps, uint nServices, string[] services);
  [DllImport("rstrtmgr.dll")] static extern int RmGetList(uint h, out uint needed, ref uint count, [In, Out] RM_PROCESS_INFO[] info, ref uint reasons);
  // One line per program that holds this file: pid|process name|friendly name
  public static string[] Who(string file) {
    var list = new List<string>(); uint h;
    if (RmStartSession(out h, 0, Guid.NewGuid().ToString()) != 0) return list.ToArray();
    try {
      if (RmRegisterResources(h, 1, new string[] { file }, 0, null, 0, null) != 0) return list.ToArray();
      uint needed = 0, count = 0, reasons = 0;
      int r = RmGetList(h, out needed, ref count, null, ref reasons);
      if (r == 234 || (r == 0 && needed > 0)) {
        var info = new RM_PROCESS_INFO[needed]; count = needed;
        r = RmGetList(h, out needed, ref count, info, ref reasons);
        if (r == 0) for (int i = 0; i < count; i++) {
          string name = "";
          try { name = Process.GetProcessById(info[i].Process.dwProcessId).ProcessName; } catch (Exception) {}
          list.Add(info[i].Process.dwProcessId + "|" + name + "|" + info[i].strAppName);
        }
      }
    } finally { RmEndSession(h); }
    return list.ToArray();
  }
}
'@
Add-Type -TypeDefinition $src

# Programs that must never be force closed (the system or the shell would break).
$protected = 'explorer', 'svchost', 'services', 'system', 'csrss', 'wininit', 'winlogon', 'lsass', 'dwm', 'smss',
  'searchindexer', 'searchhost', 'searchprotocolhost', 'msmpeng', 'trustedinstaller', 'fontdrvhost',
  'sihost', 'taskhostw', 'runtimebroker', 'ctfmon'

$appDirSlash = $AppDir.TrimEnd('\') + '\'

# Walk up from this script to find the uninstaller / PowerShell processes, so we never list ourselves.
$ignore = @{}
$ignore[[int]$PID] = $true
try {
  $cur = [int]$PID
  for ($i = 0; $i -lt 4 -and $cur -gt 4; $i++) {
    $pp = (Get-CimInstance Win32_Process -Filter "ProcessId=$cur").ParentProcessId
    if (-not $pp) { break }
    $ignore[[int]$pp] = $true; $cur = [int]$pp
  }
} catch {}

# pid -> @{ Id; Name; Friendly; Files }
function Get-Blockers {
  $found = @{}
  $files = @(Get-ChildItem -LiteralPath $AppDir -Recurse -File -Force -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -notlike 'unins*' -and $_.Name -ne 'uninstall-guard.ps1' })
  foreach ($file in $files) {
    foreach ($line in [KcLock]::Who($file.FullName)) {
      $f = $line.Split('|')
      $id = [int]$f[0]
      if ($ignore.ContainsKey($id) -or $id -le 4) { continue }
      if (-not $found.ContainsKey($id)) {
        $name = if ($f[1]) { $f[1] } else { 'unknown' }
        $friendly = if ($f.Length -ge 3) { $f[2..($f.Length - 1)] -join '|' } else { '' }
        $found[$id] = @{ Id = $id; Name = $name; Friendly = $friendly; Files = (New-Object System.Collections.ArrayList) }
      }
      [void]$found[$id].Files.Add($file.Name)
    }
  }
  # Programs that run from the app folder but hold no file the scan could see.
  foreach ($p in @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith($appDirSlash, [StringComparison]::OrdinalIgnoreCase) })) {
    if ($ignore.ContainsKey([int]$p.Id) -or $found.ContainsKey([int]$p.Id)) { continue }
    $list = New-Object System.Collections.ArrayList
    [void]$list.Add((Split-Path $p.Path -Leaf))
    $found[[int]$p.Id] = @{ Id = [int]$p.Id; Name = $p.ProcessName; Friendly = ''; Files = $list }
  }
  @($found.Values)
}

function Test-Closable($b) { $protected -notcontains $b.Name.ToLower() }

function Stop-Blockers($blockers, [bool]$asAdmin) {
  $ids = @($blockers | Where-Object { Test-Closable $_ } | ForEach-Object { $_.Id })
  if ($ids.Count -eq 0) { return }
  if ($asAdmin) {
    try {
      Start-Process powershell -Verb RunAs -WindowStyle Hidden -Wait -ArgumentList '-NoProfile', '-Command', ("Stop-Process -Id " + ($ids -join ',') + " -Force -ErrorAction SilentlyContinue")
    } catch { }   # the user said no to the permission prompt
  } else {
    Stop-Process -Id $ids -Force -ErrorAction SilentlyContinue
  }
  Start-Sleep -Milliseconds 800
}

function Show-Failed($blockers) {
  $first = $blockers[0]
  $fileName = $first.Files[0]
  $moreFiles = ($blockers | ForEach-Object { $_.Files.Count } | Measure-Object -Sum).Sum - 1
  $fileText = if ($moreFiles -gt 0) { "$fileName (and $moreFiles more)" } else { $fileName }
  $names = @($blockers | ForEach-Object {
      $n = if ($_.Friendly -and $_.Friendly.ToLower() -ne $_.Name.ToLower()) { "$($_.Friendly) ($($_.Name).exe)" } else { "$($_.Name).exe" }
      if (Test-Closable $_) { $n } else { "$n - cannot be closed here, close its window yourself" }
    })
  $programName = $names -join "`r`n   "
  $msg = "Cannot uninstall while another program is opening $fileText in this program's files.`r`n`r`n" +
    "In order to uninstall, please close the program below and try again, or you can close / force close it here directly.`r`n`r`n" +
    "   $programName"
  $height = 200 + 18 * $blockers.Count
  $f = New-Dialog 'Uninstall Failed' $msg $height
  $cb = New-Object System.Windows.Forms.CheckBox
  $cb.Text = 'Force close as admin'; $cb.AutoSize = $true
  $cb.Location = New-Object System.Drawing.Point(16, ($height - 82))
  $f.Controls.Add($cb)
  $retry = New-Button 'Try again' 188; $cancel = New-Button 'Cancel' 296; $force = New-Button 'Force Close' 404
  $retry.Top = $cancel.Top = $force.Top = $height - 44
  $retry.DialogResult = 'Retry'; $cancel.DialogResult = 'Cancel'; $force.DialogResult = 'Abort'
  $force.Enabled = [bool]@($blockers | Where-Object { Test-Closable $_ }).Count
  $f.Controls.AddRange(@($retry, $cancel, $force)); $f.AcceptButton = $retry; $f.CancelButton = $cancel
  $r = $f.ShowDialog()
  @{ Result = "$r"; Admin = $cb.Checked }
}

if ($Silent) {
  $b = Get-Blockers
  if ($b.Count -gt 0) { Stop-Blockers $b $false }
  exit 0
}

while ($true) {
  $blockers = Get-Blockers
  if ($blockers.Count -eq 0) { exit 0 }
  $ans = Show-Failed $blockers
  switch ($ans.Result) {
    'Abort' { Stop-Blockers $blockers $ans.Admin }   # Force Close, then look again
    'Retry' { }                                      # Try again
    default { exit 1 }                               # Cancel or the window was closed
  }
}
