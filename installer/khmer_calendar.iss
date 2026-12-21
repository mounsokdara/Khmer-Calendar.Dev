; Inno Setup script - Windows setup wizard for Khmer Calendar.
; Built in CI by scripts/build-installer.ps1:  iscc /DAppVersion=1.0.4 /DArch=x64|arm64|universal /DSourceDir=... [/DArm64Dir=...] /DOutDir=... khmer_calendar.iss
;   Arch=x64        installs the x64 build (also runs on Arm64 Windows 11 through emulation)
;   Arch=arm64      installs the native Arm64 build
;   Arch=universal  carries both builds (SourceDir = x64, Arm64Dir = arm64) and installs the one that matches the PC
#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #error SourceDir is required (the signed Release folder)
#endif
#ifndef OutDir
  #define OutDir "Output"
#endif
#ifndef Arch
  #define Arch "x64"
#endif
#if Arch == "universal"
  #ifndef Arm64Dir
    #error Arm64Dir is required for the universal installer
  #endif
#endif

[Setup]
AppId={{6E1B7E55-2C0F-4B8D-9B7A-3D5F0A7C41E9}
AppName=Khmer Calendar
AppVersion={#AppVersion}
AppPublisher=Dara Sok Moun
AppPublisherURL=https://github.com/mounsokdara/Khmer-Calendar
AppSupportURL=https://github.com/mounsokdara/Khmer-Calendar/issues
AppUpdatesURL=https://github.com/mounsokdara/Khmer-Calendar/releases/latest
; Per-user by default (no admin prompt); the wizard offers "all users" as an option.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
DefaultDirName={autopf}\Khmer Calendar
DefaultGroupName=Khmer Calendar
DisableProgramGroupPage=yes
LicenseFile={#SourcePath}\..\LICENSE
InfoBeforeFile={#SourcePath}\PRIVACY.txt
SetupIconFile={#SourcePath}\..\khmer_calendar\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\khmer_calendar.exe
OutputDir={#OutDir}
OutputBaseFilename=KhmerCalendar-windows-{#Arch}-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
#if Arch == "arm64"
ArchitecturesAllowed=arm64
ArchitecturesInstallIn64BitMode=arm64
#elif Arch == "universal"
ArchitecturesAllowed=x64compatible or arm64
ArchitecturesInstallIn64BitMode=x64compatible or arm64
#else
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
#endif
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
#if Arch == "universal"
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs; Check: not IsArm64
Source: "{#Arm64Dir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs; Check: IsArm64
#else
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
#endif

; Used only by the uninstaller (data question + "Uninstall Failed" dialog).
Source: "{#SourcePath}\uninstall-guard.ps1"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\Khmer Calendar"; Filename: "{app}\khmer_calendar.exe"
Name: "{group}\{cm:UninstallProgram,Khmer Calendar}"; Filename: "{uninstallexe}"
Name: "{group}\Privacy Policy"; Filename: "{app}\Privacy Policy.url"
Name: "{autodesktop}\Khmer Calendar"; Filename: "{app}\khmer_calendar.exe"; Tasks: desktopicon

[INI]
Filename: "{app}\Privacy Policy.url"; Section: "InternetShortcut"; Key: "URL"; String: "https://github.com/mounsokdara/Khmer-Calendar/blob/main/PRIVACY.md"

[UninstallDelete]
Type: files; Name: "{app}\Privacy Policy.url"
Type: files; Name: "{app}\uninstall-guard.ps1"

[Run]
Filename: "{app}\khmer_calendar.exe"; Description: "{cm:LaunchProgram,Khmer Calendar}"; Flags: nowait postinstall skipifsilent

[Code]
const
  RunKey = 'Software\Microsoft\Windows\CurrentVersion\Run';
  ApprovedRunKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run';
  ApprovedFolderKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder';
  AutostartName = 'KhmerCalendar';

function SetEnvironmentVariableW(Name, Value: String): Boolean;
  external 'SetEnvironmentVariableW@kernel32.dll stdcall';

{ The app keeps a hidden copy running (--autostart) and a background helper, so files stay locked
  even when no window is open. Close every program that runs from the install folder. }
procedure StopAppProcesses;
var
  Ps, Script: String;
  Code, I: Integer;
  Images: array of String;
begin
  SetEnvironmentVariableW('KC_APPDIR', RemoveBackslash(ExpandConstant('{app}')));
  Script :=
    'for ($i = 0; $i -lt 10; $i++) { ' +
    '$p = @(Get-Process -Name khmer-calendar-bg,update-windows,khmer_calendar -ErrorAction SilentlyContinue | ' +
    'Where-Object { $_.Path -and $_.Path.StartsWith($env:KC_APPDIR + [char]92, [StringComparison]::OrdinalIgnoreCase) }); ' +
    'if ($p.Count -eq 0) { break }; ' +
    '$p | Stop-Process -Force -ErrorAction SilentlyContinue; ' +
    'Start-Sleep -Milliseconds 500 }';
  { The uninstaller is a 32-bit program: use the 64-bit PowerShell so it can read the path of 64-bit processes. }
  Ps := ExpandConstant('{sysnative}\WindowsPowerShell\v1.0\powershell.exe');
  if not FileExists(Ps) then
    Ps := ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe');
  if FileExists(Ps) and
     Exec(Ps, '-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "' + Script + '"', '',
          SW_HIDE, ewWaitUntilTerminated, Code) and (Code = 0) then
    Exit;
  { No usable PowerShell: close by program name instead. }
  SetArrayLength(Images, 3);
  Images[0] := 'khmer-calendar-bg.exe';
  Images[1] := 'update-windows.exe';
  Images[2] := 'khmer_calendar.exe';
  for I := 0 to 2 do
    Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /T /IM ' + Images[I], '', SW_HIDE, ewWaitUntilTerminated, Code);
  Sleep(500);
end;

var
  DeleteUserData: Boolean;

function HasSwitch(const Name: String): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to ParamCount do
    if CompareText(ParamStr(I), Name) = 0 then
      Result := True;
end;

function PowerShellPath: String;
begin
  { The uninstaller is a 32-bit program: use the 64-bit PowerShell when there is one. }
  Result := ExpandConstant('{sysnative}\WindowsPowerShell\v1.0\powershell.exe');
  if not FileExists(Result) then
    Result := ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe');
end;

{ Runs uninstall-guard.ps1 (installed next to the app). Returns False when it could not run at all
  (script or PowerShell missing), so the uninstall just goes on as before. }
function RunGuard(const Mode: String; Silent: Boolean; var Code: Integer): Boolean;
var
  Script, Ps, Args: String;
begin
  Script := ExpandConstant('{app}\uninstall-guard.ps1');
  Ps := PowerShellPath;
  Result := False;
  if not (FileExists(Script) and FileExists(Ps)) then
    Exit;
  Args := '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + Script + '" -Mode ' + Mode +
    ' -AppDir "' + RemoveBackslash(ExpandConstant('{app}')) + '"';
  if Silent then
    Args := Args + ' -Silent';
  Result := Exec(Ps, Args, '', SW_HIDE, ewWaitUntilTerminated, Code);
end;

{ Order matters: ask first (Cancel must leave the app running), then close the app's own programs,
  then look for OTHER programs that still hold files of the app folder. }
function InitializeUninstall(): Boolean;
var
  Code: Integer;
begin
  Result := True;
  DeleteUserData := HasSwitch('/DELETEUSERDATA');
  if UninstallSilent then
  begin
    StopAppProcesses;
    RunGuard('guard', True, Code);  { no windows: close what can be closed, then carry on }
    Exit;
  end;
  if RunGuard('confirm', False, Code) then
  begin
    if Code = 20 then
      DeleteUserData := True
    else if Code = 1 then
    begin
      Result := False;  { Cancel: the user explicitly chose not to uninstall }
      Exit;
    end
    else if Code <> 0 then
      { The helper script hit an unexpected error instead of returning a real choice
        (0/1/20). Don't silently abort the uninstall over it: say so and carry on,
        keeping the user's data unless they passed /DELETEUSERDATA. }
      SuppressibleMsgBox(
        'Khmer Calendar could not show the "delete my data" prompt (the helper script ' +
        'hit an unexpected error). Continuing with the uninstall; your saved data will ' +
        'be kept unless you re-run uninstall with /DELETEUSERDATA.',
        mbInformation, MB_OK, IDOK);
  end;
  StopAppProcesses;
  if RunGuard('guard', False, Code) then
  begin
    if Code = 1 then
    begin
      Result := False;  { Cancel: the user chose not to force-close the blocking program }
      Exit;
    end
    else if Code <> 0 then
      SuppressibleMsgBox(
        'Khmer Calendar could not check for programs using its files (the helper script ' +
        'hit an unexpected error). Continuing with the uninstall anyway.',
        mbInformation, MB_OK, IDOK);
  end;
end;

{ Settings, reminders and events live in SharedPreferences (shared_preferences.json), the weather
  cache and the custom sound in the same per-user folders. }
procedure DeleteUserDataFolders;
var
  Roaming, Local: String;
begin
  Roaming := ExpandConstant('{userappdata}\mounsokdara');
  Local := ExpandConstant('{localappdata}\mounsokdara');
  DelTree(Roaming + '\khmer_calendar', True, True, True);
  DelTree(Local + '\khmer_calendar', True, True, True);
  RemoveDir(Roaming);  { only succeeds when empty }
  RemoveDir(Local);
  DelTree(ExpandConstant('{%TEMP}\khmer_update_dl'), True, True, True);
  DeleteFile(ExpandConstant('{%TEMP}\khmer_calendar_bg.log'));
  DeleteFile(ExpandConstant('{%TEMP}\khmer_calendar_toast.log'));
  DeleteFile(ExpandConstant('{%TEMP}\khmer_calendar_uninstall_error.log'));
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Value: String;
begin
  if CurUninstallStep = usUninstall then
    StopAppProcesses  { once more in case the app was started while the wizard was open }
  else if CurUninstallStep = usPostUninstall then
  begin
    if DeleteUserData then
      DeleteUserDataFolders;
    { Remove the autostart entry only when it points into this install. }
    if RegQueryStringValue(HKCU, RunKey, AutostartName, Value) and
       (Pos(Lowercase(RemoveBackslash(ExpandConstant('{app}'))), Lowercase(Value)) > 0) then
    begin
      RegDeleteValue(HKCU, RunKey, AutostartName);
      RegDeleteValue(HKCU, ApprovedRunKey, AutostartName);
      RegDeleteValue(HKCU, ApprovedFolderKey, 'Khmer Calendar.lnk');
      RegDeleteKeyIncludingSubkeys(HKCU, 'Software\Classes\AppUserModelId\MounSokdara.KhmerCalendar');
    end;
  end;
end;
