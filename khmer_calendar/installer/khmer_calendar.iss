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

[Icons]
Name: "{group}\Khmer Calendar"; Filename: "{app}\khmer_calendar.exe"
Name: "{group}\{cm:UninstallProgram,Khmer Calendar}"; Filename: "{uninstallexe}"
Name: "{group}\Privacy Policy"; Filename: "{app}\Privacy Policy.url"
Name: "{autodesktop}\Khmer Calendar"; Filename: "{app}\khmer_calendar.exe"; Tasks: desktopicon

[INI]
Filename: "{app}\Privacy Policy.url"; Section: "InternetShortcut"; Key: "URL"; String: "https://github.com/mounsokdara/Khmer-Calendar/blob/main/PRIVACY.md"

[UninstallDelete]
Type: files; Name: "{app}\Privacy Policy.url"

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

function IsProtectedProc(const Name: String): Boolean;
var
  L: String;
begin
  L := Lowercase(Name);
  Result := (L = 'explorer.exe') or (L = 'svchost.exe') or (L = 'services.exe') or (L = 'system') or
    (L = 'csrss.exe') or (L = 'wininit.exe') or (L = 'winlogon.exe') or (L = 'lsass.exe') or
    (L = 'dwm.exe') or (L = 'smss.exe') or (L = 'searchindexer.exe') or (L = 'searchhost.exe') or
    (L = 'msmpeng.exe') or (L = 'sihost.exe') or (L = 'taskhostw.exe') or (L = 'runtimebroker.exe') or
    (L = 'ctfmon.exe') or (L = 'fontdrvhost.exe') or (L = 'trustedinstaller.exe');
end;

{ Files in the app folder that another program keeps open. A file that is open without delete-sharing
  (a running program, a loaded DLL, an editor) cannot be renamed, so rename it and put it back. }
procedure ScanLocked(const Dir: String; Files: TStringList);
var
  FR: TFindRec;
  P, T: String;
begin
  if FindFirst(Dir + '\*', FR) then
  begin
    try
      repeat
        if (FR.Name <> '.') and (FR.Name <> '..') then
        begin
          P := Dir + '\' + FR.Name;
          if (FR.Attributes and FILE_ATTRIBUTE_DIRECTORY) <> 0 then
            ScanLocked(P, Files)
          else if CompareText(Copy(FR.Name, 1, 5), 'unins') <> 0 then
          begin
            T := P + '.kcchk';
            if RenameFile(P, T) then
              RenameFile(T, P)
            else
              Files.Add(P);
          end;
        end;
      until not FindNext(FR);
    finally
      FindClose(FR);
    end;
  end;
end;

{ Asks Windows (tasklist) which programs run [Args]; adds "pid|name" lines to Procs. }
procedure AddProcsFromTasklist(const Args: String; Procs: TStringList);
var
  Tmp, Line, Name, PidS, Entry: String;
  Lines: TArrayOfString;
  I, P, Code: Integer;
begin
  Tmp := ExpandConstant('{tmp}\kc_tasklist.txt');
  DeleteFile(Tmp);
  if not Exec(ExpandConstant('{cmd}'), '/C tasklist /FO CSV /NH ' + Args + ' > "' + Tmp + '"', '',
              SW_HIDE, ewWaitUntilTerminated, Code) then
    Exit;
  if not LoadStringsFromFile(Tmp, Lines) then
    Exit;
  for I := 0 to GetArrayLength(Lines) - 1 do
  begin
    Line := Lines[I];
    if (Length(Line) > 4) and (Line[1] = '"') then
    begin
      Delete(Line, 1, 1);
      P := Pos('"', Line);
      if P < 2 then Continue;
      Name := Copy(Line, 1, P - 1);
      Delete(Line, 1, P + 2);
      P := Pos('"', Line);
      if P < 2 then Continue;
      PidS := Copy(Line, 1, P - 1);
      if (CompareText(Copy(Name, 1, 5), 'unins') = 0) or (Copy(Name, 1, 3) = '_iu') or
         (Copy(Name, 1, 6) = '_unin.') then
        Continue;
      Entry := PidS + '|' + Name;
      if Procs.IndexOf(Entry) < 0 then
        Procs.Add(Entry);
    end;
  end;
end;

{ Programs that keep these locked files open: DLLs through the loaded-module list, EXEs by name. }
procedure FindBlockingProcs(Locked: TStringList; Procs: TStringList);
var
  I: Integer;
  Name, Ext: String;
begin
  for I := 0 to Locked.Count - 1 do
  begin
    Name := ExtractFileName(Locked[I]);
    Ext := Lowercase(ExtractFileExt(Name));
    if Ext = '.dll' then
      AddProcsFromTasklist('/M "' + Name + '"', Procs)
    else if Ext = '.exe' then
      AddProcsFromTasklist('/FI "IMAGENAME eq ' + Name + '"', Procs);
  end;
end;

function ProcPid(const Entry: String): String;
begin
  Result := Copy(Entry, 1, Pos('|', Entry) - 1);
end;

function ProcName(const Entry: String): String;
begin
  Result := Copy(Entry, Pos('|', Entry) + 1, Length(Entry));
end;

function HasClosable(Procs: TStringList): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to Procs.Count - 1 do
    if not IsProtectedProc(ProcName(Procs[I])) then
      Result := True;
end;

procedure ForceCloseProcs(Procs: TStringList; AsAdmin: Boolean);
var
  I, Code: Integer;
  Args: String;
begin
  Args := '';
  for I := 0 to Procs.Count - 1 do
    if not IsProtectedProc(ProcName(Procs[I])) then
      Args := Args + ' /PID ' + ProcPid(Procs[I]);
  if Args = '' then
    Exit;
  if AsAdmin then
    ShellExec('runas', ExpandConstant('{sys}\taskkill.exe'), '/F' + Args, '', SW_HIDE, ewWaitUntilTerminated, Code)
  else
    Exec(ExpandConstant('{sys}\taskkill.exe'), '/F' + Args, '', SW_HIDE, ewWaitUntilTerminated, Code);
  Sleep(800);
end;

function MakeLabel(Form: TSetupForm; const Text: String; Left, Top, Width, Height: Integer): TNewStaticText;
begin
  Result := TNewStaticText.Create(Form);
  Result.Parent := Form;
  Result.AutoSize := False;
  Result.WordWrap := True;
  Result.SetBounds(ScaleX(Left), ScaleY(Top), ScaleX(Width), ScaleY(Height));
  Result.Caption := Text;
end;

function MakeButton(Form: TSetupForm; const Text: String; Left, Top: Integer; Modal: TModalResult): TNewButton;
begin
  Result := TNewButton.Create(Form);
  Result.Parent := Form;
  Result.SetBounds(ScaleX(Left), ScaleY(Top), ScaleX(100), ScaleY(28));
  Result.Caption := Text;
  Result.ModalResult := Modal;
end;

{ "Also delete my data" checkbox. Returns False when the user cancels. }
function AskDeleteData(var DeleteIt: Boolean): Boolean;
var
  Form: TSetupForm;
  Box: TNewCheckBox;
  Ok, Cancel: TNewButton;
begin
  Form := TSetupForm.Create(nil);
  try
    Form.Caption := 'Uninstall Khmer Calendar';
    Form.BorderStyle := bsDialog;
    Form.Position := poScreenCenter;
    Form.ClientWidth := ScaleX(460);
    Form.ClientHeight := ScaleY(150);
    MakeLabel(Form, 'Khmer Calendar will be removed from this computer.', 16, 16, 428, 32);
    Box := TNewCheckBox.Create(Form);
    Box.Parent := Form;
    Box.SetBounds(ScaleX(16), ScaleY(60), ScaleX(428), ScaleY(20));
    Box.Caption := 'Also delete my data (settings, reminders, events, saved sounds)';
    Ok := MakeButton(Form, 'Uninstall', 236, 110, mrOk);
    Cancel := MakeButton(Form, 'Cancel', 344, 110, mrCancel);
    Form.ActiveControl := Ok;
    Result := Form.ShowModal = mrOk;
    DeleteIt := Box.Checked;
  finally
    Form.Free;
  end;
end;

{ The "Uninstall Failed" dialog. Returns 0 = Try again, 1 = Cancel, 2 = Force Close. }
function ShowBlockedDialog(const Msg: String; CanForce: Boolean; var AsAdmin: Boolean): Integer;
var
  Form: TSetupForm;
  Box: TNewCheckBox;
  Retry, Cancel, Force: TNewButton;
  R: Integer;
begin
  Form := TSetupForm.Create(nil);
  try
    Form.Caption := 'Uninstall Failed';
    Form.BorderStyle := bsDialog;
    Form.Position := poScreenCenter;
    Form.ClientWidth := ScaleX(520);
    Form.ClientHeight := ScaleY(250);
    MakeLabel(Form, Msg, 16, 16, 488, 150);
    Box := TNewCheckBox.Create(Form);
    Box.Parent := Form;
    Box.SetBounds(ScaleX(16), ScaleY(176), ScaleX(300), ScaleY(20));
    Box.Caption := 'Force close as admin';
    Box.Enabled := CanForce;
    Retry := MakeButton(Form, 'Try again', 196, 210, mrRetry);
    Cancel := MakeButton(Form, 'Cancel', 304, 210, mrCancel);
    Force := MakeButton(Form, 'Force Close', 412, 210, mrAbort);
    Force.Enabled := CanForce;
    Form.ActiveControl := Retry;
    R := Form.ShowModal;
    AsAdmin := Box.Checked;
    if R = mrRetry then Result := 0
    else if R = mrAbort then Result := 2
    else Result := 1;
  finally
    Form.Free;
  end;
end;

{ Looks for other programs that hold files of the app folder. True = nothing blocks (or the user
  closed it); False = the user cancelled. }
function NoBlockers: Boolean;
var
  Locked, Procs: TStringList;
  Msg, FileText, ProgText: String;
  I, Choice: Integer;
  AsAdmin: Boolean;
begin
  Result := True;
  while True do
  begin
    Locked := TStringList.Create;
    Procs := TStringList.Create;
    try
      ScanLocked(RemoveBackslash(ExpandConstant('{app}')), Locked);
      if Locked.Count = 0 then
        Exit;
      FindBlockingProcs(Locked, Procs);
      FileText := ExtractFileName(Locked[0]);
      if Locked.Count > 1 then
        FileText := FileText + ' (and ' + IntToStr(Locked.Count - 1) + ' more)';
      ProgText := '';
      for I := 0 to Procs.Count - 1 do
      begin
        ProgText := ProgText + #13#10 + '   ' + ProcName(Procs[I]) + ' (pid ' + ProcPid(Procs[I]) + ')';
        if IsProtectedProc(ProcName(Procs[I])) then
          ProgText := ProgText + ' - close its window yourself';
      end;
      if ProgText = '' then
        ProgText := #13#10 + '   another program (close it yourself, Windows would not tell which)';
      Msg := 'Cannot uninstall while another program is opening ' + FileText + ' in this program''s files.' +
        #13#10#13#10 + 'In order to uninstall, please close the program below and try again, or you can ' +
        'close / force close it here directly.' + #13#10 + ProgText;
      Choice := ShowBlockedDialog(Msg, HasClosable(Procs), AsAdmin);
      if Choice = 1 then
      begin
        Result := False;
        Exit;
      end;
      if Choice = 2 then
        ForceCloseProcs(Procs, AsAdmin);
    finally
      Locked.Free;
      Procs.Free;
    end;
  end;
end;

{ Order matters: ask first (Cancel must leave the app running), then close the app's own programs,
  then look for OTHER programs that still hold files of the app folder. }
function InitializeUninstall(): Boolean;
var
  DeleteIt: Boolean;
begin
  Result := True;
  DeleteUserData := HasSwitch('/DELETEUSERDATA');
  if UninstallSilent then
  begin
    StopAppProcesses;  { no windows in silent mode: close the app and carry on }
    Exit;
  end;
  DeleteIt := DeleteUserData;
  if not AskDeleteData(DeleteIt) then
  begin
    Result := False;
    Exit;
  end;
  DeleteUserData := DeleteIt;
  StopAppProcesses;
  Result := NoBlockers;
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
