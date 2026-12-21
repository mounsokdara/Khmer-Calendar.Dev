// Khmer Calendar uninstaller for Windows (uninstall.exe). Installed by the setup wizard only,
// never part of the portable zip. No script files: PowerShell is only used in memory.
//
//   1. find where the data is, ask (with "Also delete my data")
//   2. copy itself to %TEMP% and create a one-time scheduled task that runs the copy
//   3. the copy closes the app, shows "Another app is open" while other programs hold files,
//      then deletes the program files and the user data
//
//   uninstall.exe [/VERYSILENT] [/DELETEUSERDATA]
//
// Log: %TEMP%\khmer_calendar_uninstall.log
import 'dart:convert';
import 'dart:io';

const _appName = 'Khmer Calendar';
const _taskName = 'KhmerCalendarUninstall';
const _uninstallKey =
    r'Software\Microsoft\Windows\CurrentVersion\Uninstall\{6E1B7E55-2C0F-4B8D-9B7A-3D5F0A7C41E9}_is1';
final _env = Platform.environment;
final _temp = Directory.systemTemp.path;

void _say(String m) {
  try {
    File('$_temp\\khmer_calendar_uninstall.log')
        .writeAsStringSync('${DateTime.now().toIso8601String()} $m\n', mode: FileMode.append);
  } catch (_) {}
}

Future<ProcessResult> _ps(String script, [Map<String, String> env = const {}]) {
  final bytes = <int>[];
  for (final u in "\$ProgressPreference = 'SilentlyContinue'\n$script".codeUnits) {
    bytes..add(u & 0xff)..add(u >> 8);
  }
  return Process.run(
    'powershell',
    ['-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', '-EncodedCommand', base64Encode(bytes)],
    environment: env,
  );
}

/// Shared look of every window: white page with the app icon and a heading, grey button bar.
const _ui = r'''
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -Namespace Kc -Name Dpi -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();'
[void][Kc.Dpi]::SetProcessDPIAware()
[System.Windows.Forms.Application]::EnableVisualStyles()
$global:r = 1
function New-Window($heading, $text) {
  $f = New-Object System.Windows.Forms.Form -Property @{ Text = 'Uninstall Khmer Calendar'; TopMost = $true; StartPosition = 'CenterScreen'; FormBorderStyle = 'FixedDialog'; MaximizeBox = $false; MinimizeBox = $false; BackColor = 'White'; Font = (New-Object System.Drawing.Font('Segoe UI', 10)) }
  $f.SuspendLayout()
  $f.AutoScaleDimensions = New-Object System.Drawing.SizeF(96, 96); $f.AutoScaleMode = 'Dpi'
  $icon = [System.Drawing.Icon]::ExtractAssociatedIcon($env:KC_ICON_EXE)
  $f.Icon = $icon
  $f.Controls.Add((New-Object System.Windows.Forms.PictureBox -Property @{ Image = $icon.ToBitmap(); SizeMode = 'Zoom'; Location = '24,22'; Size = '40,40' }))
  $f.Controls.Add((New-Object System.Windows.Forms.Label -Property @{ Text = $heading; Font = (New-Object System.Drawing.Font('Segoe UI Semibold', 14)); Location = '76,28'; AutoSize = $true }))
  $l = New-Object System.Windows.Forms.Label -Property @{ Text = $text; Location = '24,82'; AutoSize = $true; MaximumSize = '512,0' }
  $f.Controls.Add($l)
  $script:body = $l
  $script:bar = New-Object System.Windows.Forms.FlowLayoutPanel -Property @{ Dock = 'Bottom'; Height = 60; FlowDirection = 'RightToLeft'; BackColor = '#F3F3F3'; Padding = '12,12,12,0' }
  $f
}
function Add-Button($text, $code) {
  $b = New-Object System.Windows.Forms.Button -Property @{ Text = $text; Tag = $code; AutoSize = $true; MinimumSize = '104,34'; FlatStyle = 'System' }
  $b.Add_Click({ $global:r = [int]$this.Tag; $this.FindForm().Close() })
  $script:bar.Controls.Add($b)
  $b
}
function Show-Window($f, $height) {
  $f.ClientSize = New-Object System.Drawing.Size(560, $height)
  if ($script:bar.Controls.Count) { $f.Controls.Add($script:bar) }
  $f.ResumeLayout($false); $f.PerformLayout()
  # CI only: save a picture of the window instead of waiting for a click.
  if ($env:KC_SHOT) {
    $f.Add_Shown({
      [System.Windows.Forms.Application]::DoEvents()
      $p = New-Object System.Drawing.Bitmap($this.Width, $this.Height)
      $this.DrawToBitmap($p, (New-Object System.Drawing.Rectangle(0, 0, $this.Width, $this.Height)))
      $p.Save($env:KC_SHOT); $global:r = 0; $this.Close()
    })
  }
  [void]$f.ShowDialog()
}
''';

String? _shot;

Future<ProcessResult> _window(String script, [Map<String, String> env = const {}]) => _ps('$_ui$script', {
      ...env,
      'KC_ICON_EXE': Platform.resolvedExecutable,
      if (_shot != null) 'KC_SHOT': _shot!,
    });

/// `--preview <folder>` (CI): draw every window to a PNG; fails if one of them cannot be shown.
Future<int> _preview(String folder) async {
  Directory(folder).createSync(recursive: true);
  final windows = <String, Future<void> Function()>{
    'confirm': () => _confirm([r'C:\Users\you\AppData\Roaming\mounsokdara\khmer_calendar']),
    'another-app': () => _askAnotherApp('  - notepad.exe', true, true),
    'progress': () async {
      final file = File('$folder\\progress.txt')..writeAsStringSync('60|Deleting program files...');
      final r = await _progressWindow(file);
      if (r.exitCode != 0) throw 'progress: ${r.stderr}';
    },
    'success': () => _message('Uninstall complete', 'Khmer Calendar was uninstalled successfully.\r\n\r\nYour data was deleted.'),
    'failed': () => _failed('The uninstall failed. Some files may already have been deleted.'),
  };
  var bad = 0;
  for (final w in windows.entries) {
    _shot = '${Directory(folder).absolute.path}\\${w.key}.png';
    await w.value();
    if (!File(_shot!).existsSync()) {
      stdout.writeln('${w.key}: window was not shown');
      bad++;
    }
  }
  return bad == 0 ? 0 : 1;
}

Future<void> main(List<String> args) async {
  if (args.length == 1 && args[0] == '--probe') exit(2); // CI: the exe still starts
  if (args.length == 2 && args[0] == '--preview') {
    exitCode = await _preview(args[1]);
    return;
  }
  if (args.length == 2 && args[0] == '--run') {
    await _remove(File(args[1]));
    return;
  }
  final flags = args.map((a) => a.toUpperCase()).toSet();
  final silent = flags.contains('/VERYSILENT') || flags.contains('/SILENT');
  try {
    exitCode = await _prepare(args);
  } catch (e) {
    _say('failed to start: $e');
    if (!silent) await _failed('The uninstall could not start. Nothing was deleted.\r\n\r\n$e');
    exitCode = 1;
  }
}

// ---------------------------------------------------------------- stage 1: ask and create the task

List<String> _dataFolders(String appDir) => [
      '$appDir\\userdata',
      for (final k in ['APPDATA', 'LOCALAPPDATA'])
        if ((_env[k] ?? '').isNotEmpty) '${_env[k]}\\mounsokdara\\khmer_calendar',
    ];

bool _canWrite(String dir) {
  try {
    File('$dir\\uninstall-probe.tmp')
      ..writeAsStringSync('ok')
      ..deleteSync();
    return true;
  } catch (_) {
    return false;
  }
}

Future<int> _prepare(List<String> args) async {
  final flags = args.map((a) => a.toUpperCase()).toSet();
  final silent = flags.contains('/VERYSILENT') || flags.contains('/SILENT');
  final appDir = File(Platform.resolvedExecutable).parent.path;

  // Installed for all users: start again with administrator rights.
  if (!_canWrite(appDir) && !flags.contains('/ELEVATED')) {
    final r = await _ps(
      r"try { $p = Start-Process -FilePath $env:KC_EXE -ArgumentList $env:KC_ARGS -Verb RunAs -Wait -PassThru -ErrorAction Stop } catch { exit 1223 }; exit $p.ExitCode",
      {'KC_EXE': Platform.resolvedExecutable, 'KC_ARGS': [...args, '/ELEVATED'].join(' ')},
    );
    if (r.exitCode == 1223 && !silent) {
      await _failed('Administrator permission was not given, so nothing was deleted.');
    }
    return r.exitCode;
  }

  final data = [for (final d in _dataFolders(appDir)) if (Directory(d).existsSync()) d];
  _say('app: $appDir, data: ${data.join(', ')}');

  var deleteData = flags.contains('/DELETEUSERDATA');
  if (!silent) {
    final answer = await _confirm(data);
    if (answer == 1) {
      await _message('Uninstall cancelled', 'Nothing was deleted.');
      return 1;
    }
    deleteData = answer == 20;
  }

  final work = Directory('$_temp\\khmer_uninstall_$pid')..createSync(recursive: true);
  final copy = File(Platform.resolvedExecutable).copySync('${work.path}\\uninstall.exe');
  final plan = File('${work.path}\\plan.json')
    ..writeAsStringSync(jsonEncode({
      'appDir': appDir,
      'data': deleteData ? data : <String>[],
      'silent': silent,
      'parent': pid,
    }));
  final started = File('${work.path}\\started');

  final task = await _ps(r'''
$ErrorActionPreference = 'Stop'
$a = New-ScheduledTaskAction -Execute $env:KC_EXE -Argument ('--run "' + $env:KC_PLAN + '"')
$s = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
$u = [Security.Principal.WindowsIdentity]::GetCurrent()
$admin = ([Security.Principal.WindowsPrincipal]$u).IsInRole('Administrators')
$p = New-ScheduledTaskPrincipal -UserId $u.Name -LogonType Interactive -RunLevel $(if ($admin) { 'Highest' } else { 'Limited' })
Register-ScheduledTask -TaskName $env:KC_TASK -Action $a -Settings $s -Principal $p -Force | Out-Null
Start-ScheduledTask -TaskName $env:KC_TASK
''', {'KC_EXE': copy.path, 'KC_PLAN': plan.path, 'KC_TASK': _taskName});
  _say('task: exit ${task.exitCode} ${task.stderr}');

  for (var i = 0; i < 50 && task.exitCode == 0 && !started.existsSync(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  if (!started.existsSync()) {
    _say('the task did not start, running the copy directly');
    await _ps(r"Unregister-ScheduledTask -TaskName $env:KC_TASK -Confirm:$false -ErrorAction SilentlyContinue",
        {'KC_TASK': _taskName});
    await Process.start(copy.path, ['--run', plan.path],
        workingDirectory: work.path, mode: ProcessStartMode.detached);
  }
  return 0; // leave now so uninstall.exe itself can be deleted
}

/// 0 = keep data, 20 = delete data, 1 = cancel.
Future<int> _confirm(List<String> data) async {
  final r = await _window(r'''
$f = New-Window 'Uninstall Khmer Calendar?' "This removes Khmer Calendar from this computer.`r`n`r`nYour data is stored in:`r`n$env:KC_DATA"
$c = New-Object System.Windows.Forms.CheckBox -Property @{ Text = 'Also delete my data (settings, reminders, events and saved sounds)'; Checked = $true; AutoSize = $true }
$c.Location = New-Object System.Drawing.Point(24, ($script:body.GetPreferredSize('512,0').Height + 100))
$f.Controls.Add($c)
$no = Add-Button 'Cancel' 1
$ok = Add-Button 'Uninstall' 0
$f.AcceptButton = $ok; $f.CancelButton = $no
Show-Window $f ($c.Top + 104)
if ($global:r -ne 0) { exit 1 }
if ($c.Checked) { exit 20 }
exit 0
''', {'KC_DATA': data.isEmpty ? '(no saved data found)' : data.join('\r\n')});
  return r.exitCode == 0 || r.exitCode == 20 ? r.exitCode : 1;
}

// ---------------------------------------------------------------- stage 2: close, check, delete

Future<void> _remove(File planFile) async {
  final work = planFile.parent;
  File('${work.path}\\started').writeAsStringSync('ok');
  final progress = _Progress(File('${work.path}\\progress.txt'));
  var silent = false;
  try {
    final plan = jsonDecode(planFile.readAsStringSync()) as Map<String, dynamic>;
    final appDir = plan['appDir'] as String;
    final data = (plan['data'] as List).cast<String>();
    silent = plan['silent'] as bool;
    if (!File('$appDir\\khmer_calendar.exe').existsSync()) throw 'This is not a Khmer Calendar folder: $appDir';

    if (!silent) await progress.open();
    progress.set(5, 'Preparing...');
    await _ps(r"Wait-Process -Id $env:KC_PID -Timeout 30 -ErrorAction SilentlyContinue",
        {'KC_PID': '${plan['parent']}'});
    progress.set(15, 'Closing Khmer Calendar...');
    await _closeOwnProcesses(appDir);
    progress.set(30, 'Checking for other open apps...');
    if (!await _waitForOtherApps(appDir, data, silent)) {
      await progress.close();
      await _message('Uninstall cancelled', 'Nothing was deleted.');
      return;
    }

    final left = <String>[];
    for (var i = 0; i < data.length; i++) {
      progress.set(45 + 15 * i ~/ data.length, 'Deleting your data...');
      await _delete(Directory(data[i]), left);
      if (!data[i].startsWith(appDir)) _removeIfEmpty(Directory(data[i]).parent);
    }
    await _deleteProgram(appDir, left, progress);
    progress.set(90, 'Removing shortcuts...');
    final integration = await _deleteIntegration(appDir);
    if (integration.exitCode != 0) {
      _say('shortcuts: ${integration.stderr}');
      left.add('Some shortcuts or the "Installed apps" entry');
    }
    progress.set(95, 'Cleaning temporary files...');
    for (final name in ['khmer_update_dl', 'khmer_update_stage', 'khmer_calendar_fired']) {
      await _delete(Directory('$_temp\\$name'), []);
    }
    _say(left.isEmpty ? 'done' : 'left behind: ${left.join(', ')}');
    progress.set(100, 'Finished');
    await progress.close();
    if (silent) return;
    if (left.isEmpty) {
      await _message('Uninstall complete', '$_appName was uninstalled successfully.\r\n\r\n'
          '${data.isEmpty ? 'No saved data was deleted.' : 'Your data was deleted.'}');
    } else {
      await _failed('The uninstall did not finish completely. These could not be deleted:\r\n\r\n'
          '${left.take(10).join('\r\n')}');
    }
  } catch (e) {
    _say('failed: $e');
    await progress.close();
    if (!silent) {
      await _failed('The uninstall failed. Some files may already have been deleted.\r\n\r\n$e');
    }
  } finally {
    await progress.close();
    // Remove the task, then this temporary copy once it has exited.
    await _ps(r"Unregister-ScheduledTask -TaskName $env:KC_TASK -Confirm:$false -ErrorAction SilentlyContinue",
        {'KC_TASK': _taskName});
    await _ps(
      r"Start-Process powershell -WindowStyle Hidden -ArgumentList '-NoProfile', '-Command', 'Wait-Process -Id $env:KC_PID -ErrorAction SilentlyContinue; Start-Sleep 1; Remove-Item -LiteralPath $env:KC_WORK -Recurse -Force'",
      {'KC_PID': '$pid', 'KC_WORK': work.path},
    );
  }
}

/// Progress bar window. It runs as its own PowerShell process and reads "percent|text" from a file.
class _Progress {
  _Progress(this.file);
  final File file;
  Future<ProcessResult>? _process;

  Future<void> open() async {
    set(0, 'Starting...');
    _process = _progressWindow(file);
  }

  void set(int percent, String text) => _write('$percent|$text');

  Future<void> close() async {
    final process = _process;
    if (process == null) return;
    _process = null;
    await Future<void>.delayed(const Duration(milliseconds: 600)); // let the last step be seen
    _write('close');
    await process.timeout(const Duration(seconds: 5), onTimeout: () => ProcessResult(0, 1, '', ''));
  }

  void _write(String line) {
    try {
      file.writeAsStringSync(line);
    } catch (_) {} // the window may be reading it: the next step writes again
  }
}

Future<ProcessResult> _progressWindow(File file) => _window(r'''
$f = New-Window 'Uninstalling...' 'Starting...'
$f.ControlBox = $false
$b = New-Object System.Windows.Forms.ProgressBar -Property @{ Location = '24,116'; Size = '512,22' }
$f.Controls.Add($b)
$t = New-Object System.Windows.Forms.Timer -Property @{ Interval = 150 }
$t.Add_Tick({
  if (-not (Get-Process -Id $env:KC_PID -ErrorAction SilentlyContinue)) { $f.Close(); return }
  $line = Get-Content -LiteralPath $env:KC_FILE -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($line -eq 'close') { $f.Close(); return }
  if ($line -match '^(\d+)\|(.*)$') { $b.Value = [Math]::Min(100, [int]$Matches[1]); $script:body.Text = $Matches[2] }
})
$t.Start()
if ($env:KC_SHOT) { $b.Value = 60; $script:body.Text = 'Deleting program files...' }
Show-Window $f 164
exit 0
''', {'KC_FILE': file.path, 'KC_PID': '$pid'});

/// The app keeps a hidden copy and a background helper running.
Future<void> _closeOwnProcesses(String appDir) => _ps(r'''
for ($i = 0; $i -lt 10; $i++) {
  $p = @(Get-Process -Name khmer_calendar, khmer-calendar-bg, update-windows -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -and $_.Path.StartsWith($env:KC_DIR, [StringComparison]::OrdinalIgnoreCase) })
  if ($p.Count -eq 0) { break }
  $p | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 500
}
''', {'KC_DIR': '$appDir\\'});

/// Programs holding a file of the app or data folders (Windows Restart Manager) or running from
/// the app folder. One "pid|name" per program.
const _findScript = r'''
$src = @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class KcLock {
  [StructLayout(LayoutKind.Sequential)] struct Unique { public int Id; public System.Runtime.InteropServices.ComTypes.FILETIME Start; }
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Info {
    public Unique Process;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)] public string AppName;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string ServiceName;
    public int Type; public uint Status; public uint Session; [MarshalAs(UnmanagedType.Bool)] public bool Restartable; }
  [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)] static extern int RmStartSession(out uint h, int flags, string key);
  [DllImport("rstrtmgr.dll")] static extern int RmEndSession(uint h);
  [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)] static extern int RmRegisterResources(uint h, uint n, string[] files, uint na, Unique[] apps, uint ns, string[] services);
  [DllImport("rstrtmgr.dll")] static extern int RmGetList(uint h, out uint needed, ref uint count, [In, Out] Info[] info, ref uint reasons);
  public static int[] Who(string[] files) {
    var ids = new List<int>(); uint h;
    if (files.Length == 0 || RmStartSession(out h, 0, Guid.NewGuid().ToString()) != 0) return ids.ToArray();
    try {
      if (RmRegisterResources(h, (uint)files.Length, files, 0, null, 0, null) != 0) return ids.ToArray();
      uint needed = 0, count = 0, reasons = 0;
      if (RmGetList(h, out needed, ref count, null, ref reasons) == 234) {
        var info = new Info[needed]; count = needed;
        if (RmGetList(h, out needed, ref count, info, ref reasons) == 0)
          for (int i = 0; i < count; i++) ids.Add(info[i].Process.Id);
      }
    } finally { RmEndSession(h); }
    return ids.ToArray();
  }
}
'@
Add-Type -TypeDefinition $src
$dirs = $env:KC_DIRS.Split('|') | Where-Object { Test-Path -LiteralPath $_ }
$files = [string[]]@($dirs | ForEach-Object { Get-ChildItem -LiteralPath $_ -Recurse -File -Force -ErrorAction SilentlyContinue } | ForEach-Object { $_.FullName })
$ids = @([KcLock]::Who($files))
$ids += @(Get-Process | Where-Object { $_.Path -and $_.Path.StartsWith($env:KC_APP, [StringComparison]::OrdinalIgnoreCase) } | ForEach-Object { $_.Id })
$ids | Sort-Object -Unique | Where-Object { $_ -gt 4 -and $_ -ne $PID -and $_ -ne [int]$env:KC_SELF } |
  ForEach-Object { $p = Get-Process -Id $_ -ErrorAction SilentlyContinue; if ($p) { "$($p.Id)|$($p.ProcessName)" } }
''';

const _protected = {
  'explorer', 'svchost', 'services', 'system', 'csrss', 'wininit', 'winlogon', 'lsass', 'dwm',
  'searchindexer', 'searchprotocolhost', 'msmpeng', 'trustedinstaller', 'sihost', 'runtimebroker',
};

Future<bool> _waitForOtherApps(String appDir, List<String> data, bool silent) async {
  var forced = false;
  for (var round = 0;; round++) {
    final r = await _ps(_findScript,
        {'KC_DIRS': [appDir, ...data].join('|'), 'KC_APP': '$appDir\\', 'KC_SELF': '$pid'});
    final found = <int, String>{};
    for (final line in '${r.stdout}'.split(RegExp(r'[\r\n]+'))) {
      final f = line.trim().split('|');
      final id = f.length == 2 ? int.tryParse(f[0]) : null;
      if (id != null) found[id] = f[1];
    }
    if (found.isEmpty) return true;
    final ids = [
      for (final e in found.entries)
        if (!_protected.contains(e.value.toLowerCase())) e.key,
    ];
    _say('open: ${found.values.join(', ')}');
    if (silent) {
      if (round > 0) return true; // closed what it could; leftovers are logged
      await _close(ids, false);
      continue;
    }
    final choice = await _askAnotherApp(
        found.values.map((n) => '  - $n.exe').join('\r\n'), ids.isNotEmpty, forced);
    if (choice == 2 || choice == 3) {
      await _close(ids, choice == 3);
      forced = true;
    } else if (choice != 0) {
      return false;
    }
  }
}

Future<void> _close(List<int> ids, bool admin) async {
  if (ids.isEmpty) return;
  if (admin) {
    await _ps(
      r"try { Start-Process taskkill.exe -ArgumentList $env:KC_ARGS -Verb RunAs -Wait -WindowStyle Hidden } catch { }",
      {'KC_ARGS': '${ids.map((i) => '/PID $i').join(' ')} /F'},
    );
  } else {
    for (final id in ids) {
      await Process.run('taskkill', ['/PID', '$id', '/F']);
    }
  }
  await Future<void>.delayed(const Duration(seconds: 1));
}

/// 0 = try again, 2 = force close, 3 = force close as admin, anything else = cancel.
Future<int> _askAnotherApp(String names, bool canForce, bool canAdmin) async {
  final r = await _window(r'''
$f = New-Window 'Another app is open' "These apps are using Khmer Calendar files:`r`n`r`n$env:KC_NAMES`r`n`r`nClose them, then click Try again. Force close loses unsaved work."
[void](Add-Button 'Cancel' 1)
if ($env:KC_ADMIN -eq '1') { [void](Add-Button 'Force close as admin' 3) }
if ($env:KC_FORCE -eq '1') { [void](Add-Button 'Force close' 2) }
$f.AcceptButton = Add-Button 'Try again' 0
Show-Window $f ($script:body.GetPreferredSize('512,0').Height + 164)
exit $global:r
''', {'KC_NAMES': names, 'KC_FORCE': canForce ? '1' : '0', 'KC_ADMIN': canForce && canAdmin ? '1' : '0'});
  return r.exitCode;
}

Future<void> _delete(FileSystemEntity e, List<String> left) async {
  for (var attempt = 0; attempt < 15; attempt++) {
    try {
      if (FileSystemEntity.typeSync(e.path) == FileSystemEntityType.notFound) return;
      e.deleteSync(recursive: true);
      return;
    } on FileSystemException {
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
  }
  left.add(e.path);
}

void _removeIfEmpty(Directory d) {
  try {
    d.deleteSync();
  } catch (_) {}
}

/// Deletes only what belongs to the app, so other files in a shared install folder survive.
Future<void> _deleteProgram(String appDir, List<String> left, _Progress progress) async {
  const own = {
    'khmer_calendar.exe', 'khmer-calendar-bg.exe', 'update-windows.exe', 'uninstall.exe',
    'portable.flag', 'privacy policy.url', 'unins000.exe', 'unins000.dat', 'uninstall-guard.ps1',
  };
  final dir = Directory(appDir);
  final entries = dir.listSync(followLinks: false)
    // The main program goes last, so a half-finished uninstall can be run again.
    ..sort((a, b) => a.path.endsWith('khmer_calendar.exe') ? 1 : (b.path.endsWith('khmer_calendar.exe') ? -1 : 0));
  for (var i = 0; i < entries.length; i++) {
    final e = entries[i];
    progress.set(60 + 25 * i ~/ entries.length, 'Deleting program files...');
    final name = e.path.substring(appDir.length + 1).toLowerCase();
    if ((e is Directory && name == 'data') || (e is File && (own.contains(name) || name.endsWith('.dll')))) {
      await _delete(e, left);
    }
  }
  _removeIfEmpty(dir);
}

/// Shortcuts, autostart, toast identity and the "Installed apps" entry.
Future<ProcessResult> _deleteIntegration(String appDir) => _ps(r'''
$shell = New-Object -ComObject WScript.Shell
foreach ($root in [Environment]::GetFolderPath('Programs'), [Environment]::GetFolderPath('CommonPrograms')) {
  if ($root) { Remove-Item -LiteralPath (Join-Path $root 'Khmer Calendar'), (Join-Path $root 'Khmer Calendar.lnk') -Recurse -Force -ErrorAction SilentlyContinue }
}
foreach ($root in [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('CommonDesktopDirectory'), [Environment]::GetFolderPath('Startup')) {
  if (-not $root) { continue }
  $lnk = Join-Path $root 'Khmer Calendar.lnk'
  if ((Test-Path -LiteralPath $lnk) -and $shell.CreateShortcut($lnk).TargetPath.StartsWith($env:KC_DIR, [StringComparison]::OrdinalIgnoreCase)) { Remove-Item -LiteralPath $lnk -Force }
}
$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$v = (Get-ItemProperty -Path $run -Name KhmerCalendar -ErrorAction SilentlyContinue).KhmerCalendar
if ($v -and $v.ToLower().Contains($env:KC_DIR.ToLower())) {
  Remove-ItemProperty -Path $run -Name KhmerCalendar -ErrorAction SilentlyContinue
  Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' -Name KhmerCalendar -ErrorAction SilentlyContinue
  Remove-Item -Path 'HKCU:\Software\Classes\AppUserModelId\MounSokdara.KhmerCalendar' -Recurse -Force -ErrorAction SilentlyContinue
}
foreach ($hive in 'HKCU', 'HKLM') {
  $key = "$hive\$env:KC_KEY"
  $where = (Get-ItemProperty -Path "Registry::$($key -replace '^HKCU','HKEY_CURRENT_USER' -replace '^HKLM','HKEY_LOCAL_MACHINE')" -ErrorAction SilentlyContinue).InstallLocation
  if ($where -and $where.TrimEnd('\') -eq $env:KC_DIR.TrimEnd('\')) { reg.exe delete $key /f /reg:64 | Out-Null }
}
''', {'KC_DIR': '$appDir\\', 'KC_KEY': _uninstallKey});

Future<void> _message(String heading, String text) async {
  final r = await _window(r'''
$f = New-Window $env:KC_HEAD $env:KC_MSG
$f.AcceptButton = Add-Button 'OK' 0
Show-Window $f ($script:body.GetPreferredSize('512,0').Height + 164)
exit 0
''', {'KC_HEAD': heading, 'KC_MSG': text});
  if (r.exitCode != 0) _say('message window: ${r.stderr}');
}

Future<void> _failed(String text) =>
    _message('Uninstall failed', '$text\r\n\r\nDetails: $_temp\\khmer_calendar_uninstall.log');
