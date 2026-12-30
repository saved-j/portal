; Rendered by setup.dart from make_config.yaml: every {{NAME}} is filled there.
[Setup]
AppId={{APP_ID}}
AppVersion={{APP_VERSION}}
AppName={{DISPLAY_NAME}}
AppPublisher={{PUBLISHER_NAME}}
AppPublisherURL={{PUBLISHER_URL}}
AppSupportURL={{PUBLISHER_URL}}
AppUpdatesURL={{PUBLISHER_URL}}
DefaultDirName={{INSTALL_DIR_NAME}}
DisableProgramGroupPage=yes
OutputDir={{OUTPUT_DIR}}
OutputBaseFilename={{OUTPUT_BASE_FILENAME}}
Compression=lzma
SolidCompression=yes
SetupIconFile={{SETUP_ICON_FILE}}
WizardStyle=modern
PrivilegesRequired={{PRIVILEGES_REQUIRED}}
ArchitecturesAllowed={{ARCH}}
ArchitecturesInstallIn64BitMode={{ARCH}}
UninstallDisplayIcon={uninstallexe}
ChangesAssociations=yes
UsePreviousAppDir=yes
UsePreviousGroup=yes
UsePreviousTasks=yes
; A same-AppId upgrade must never append 0.7.77 records to the new uninstaller.
UninstallLogMode=new

[Code]
const
  SHCNE_ASSOCCHANGED = $08000000;
  SHCNF_IDLIST = $0000;
  HelperService = '{{HELPER_SERVICE}}';
  PreviousHelperService = '{{PREVIOUS_HELPER_SERVICE}}';
  AdoptLegacy = {{ADOPT_LEGACY}};
  LegacyUninstallKey = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\728B3532-C74B-4870-9068-BE70FE12A3E6_is1';
  LegacyHelperService = 'FlClashHelperService';
  InstalledUninstallKey = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{{APP_ID}}_is1';
  // Where the previous install goes instead of the bin: same volume as its own
  // directory, so moving it is a rename, and under {app}, so a failed upgrade
  // leaves the way back next to what it replaces.
  LegacyVault = 'legacy-uninstaller';
  RestoreNote = 'RESTORE.txt';
  RetiredSuffix = '.retired';

var
  IsUpgrade: Boolean;
  PreviousVersion: String;
  HelperHeld: Boolean;
  HelperStartMode: Cardinal;
  LegacyRoot: Integer;
  LegacyDir: String;
  SnapshotVault: String;
  InstallSucceeded: Boolean;

procedure SHChangeNotify(wEventId: Integer; uFlags: Integer; dwItem1: Integer; dwItem2: Integer); external 'SHChangeNotify@shell32.dll stdcall';

function RunHidden(const Filename, Params: String): Integer;
var
  ResultCode: Integer;
begin
  ResultCode := -1;
  Exec(Filename, Params, '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Result := ResultCode;
end;

function PsQuote(const Value: String): String;
begin
  Result := Value;
  StringChangeEx(Result, '''', '''''', True);
end;

// Stops only processes whose executable is inside Dir: a foreign FlClashX,
// Koala Clash or another copy that shares a global image name keeps running.
function StopOwnedProcess(const ImageName, Dir: String): Boolean;
var
  Name: String;
  Script: String;
begin
  Name := ChangeFileExt(ExtractFileName(ImageName), '');
  Script := '-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "' +
    '$dir = ''' + PsQuote(AddBackslash(Dir)) + '''; ' +
    'Get-Process -Name ''' + PsQuote(Name) + ''' -ErrorAction SilentlyContinue | ' +
    'Where-Object { $_.Path -and $_.Path.StartsWith($dir, [StringComparison]::OrdinalIgnoreCase) } | ' +
    'Stop-Process -Force -ErrorAction SilentlyContinue"';
  Result := (RunHidden('powershell.exe', Script) = 0);
end;

procedure KillProcess(const Name: String);
begin
  StopOwnedProcess(Name, ExpandConstant('{app}'));
end;

// The stable app and a pre-release run Cores of the same name, so only the
// one started from this install goes.
procedure KillCore;
begin
  StopOwnedProcess('FlClashCore.exe', ExpandConstant('{app}'));
end;

function ServiceImagePath(const Name: String): String;
var
  Value: String;
begin
  Value := '';
  if RegQueryStringValue(HKEY_LOCAL_MACHINE, 'SYSTEM\CurrentControlSet\Services\' + Name, 'ImagePath', Value) then
    Result := Value
  else
    Result := '';
end;

// A service belongs to this installation only when its ImagePath is inside
// Dir; a foreign service that shares the name is left alone.
function ServiceOwnedBy(const Name, Dir: String): Boolean;
var
  ImagePath: String;
begin
  ImagePath := ServiceImagePath(Name);
  Result := (ImagePath <> '') and
            (Pos(Lowercase(AddBackslash(Dir)), Lowercase(ImagePath)) > 0);
end;

function ServiceStopped(const Name: String): Boolean;
begin
  Result := (RunHidden('powershell.exe', '-NoProfile -NonInteractive -Command "' +
    '$s = Get-Service -Name ''' + Name + ''' -ErrorAction SilentlyContinue; ' +
    'if ($null -eq $s -or $s.Status -eq ''Stopped'') { exit 0 } else { exit 1 }"') = 0);
end;

function ServiceKeyExists(const Name: String): Boolean;
begin
  Result := RegKeyExists(HKEY_LOCAL_MACHINE, 'SYSTEM\CurrentControlSet\Services\' + Name);
end;

// Stopping is idempotent by state, not by one exit code: an absent or already
// Stopped service succeeds without net stop, STOP_PENDING is waited for a
// bounded time, and the net.exe code is returned for the diagnostic.
function StopOwnedService(const Name: String; Attempts: Integer; var NetCode: Integer): Boolean;
var
  I: Integer;
begin
  NetCode := 0;
  Result := ServiceStopped(Name);
  if Result then
    Exit;
  NetCode := RunHidden('net.exe', 'stop "' + Name + '"');
  Log('net stop ' + Name + ' exited ' + IntToStr(NetCode));
  for I := 1 to Attempts do
  begin
    Result := ServiceStopped(Name);
    if Result then
      Exit;
    Sleep(500);
  end;
  Result := ServiceStopped(Name);
end;

function WaitServiceRemoved(const Name: String; Attempts: Integer): Boolean;
var
  I: Integer;
begin
  Result := not ServiceKeyExists(Name);
  for I := 1 to Attempts do
  begin
    if Result then
      Exit;
    Sleep(500);
    Result := not ServiceKeyExists(Name);
  end;
end;

// The Helper of the previous release was registered under its former FlClashX
// name. It is retired only when it starts from this installation, so a separate
// FlClashX install keeps its own Helper. The old exe stays on disk: it is no
// longer registered and nothing launches it.
procedure RetirePreviousHelper;
var
  Dir: String;
  NetCode, DeleteCode: Integer;
begin
  if CompareText(PreviousHelperService, HelperService) = 0 then
    Exit;
  if not ServiceOwnedBy(PreviousHelperService, ExpandConstant('{app}')) then
    Exit;
  Dir := AddBackslash(ExpandConstant('{app}'));
  RunHidden('sc.exe', 'config "' + PreviousHelperService + '" start= disabled');
  if not StopOwnedService(PreviousHelperService, 30, NetCode) then
    Log('previous Helper ' + PreviousHelperService + ' not stopped; net stop exit ' + IntToStr(NetCode));
  StopOwnedProcess(PreviousHelperService + '.exe', Dir);
  DeleteCode := RunHidden('sc.exe', 'delete "' + PreviousHelperService + '"');
  if not WaitServiceRemoved(PreviousHelperService, 30) then
    Log('cannot retire previous Helper service ' + PreviousHelperService + '; sc delete exit ' + IntToStr(DeleteCode));
end;

// The client goes first so it cannot bring the Helper back, and the Helper is
// disabled before it stops because the SCM restarts a killed Helper in 5 s.
// Both service and processes are touched only when they come from {app}.
procedure ShutDownApp;
var
  NetCode: Integer;
begin
  KillProcess('{{EXECUTABLE_NAME}}');
  if ServiceOwnedBy(HelperService, ExpandConstant('{app}')) then
  begin
    HelperStartMode := 3;
    RegQueryDWordValue(HKEY_LOCAL_MACHINE,
      'SYSTEM\CurrentControlSet\Services\' + HelperService, 'Start', HelperStartMode);
    HelperHeld := RunHidden('sc.exe', 'config "' + HelperService + '" start= disabled') = 0;
    if not StopOwnedService(HelperService, 30, NetCode) then
      Log('Portal Helper ' + HelperService + ' not stopped; net stop exit ' + IntToStr(NetCode));
    KillProcess(HelperService + '.exe');
  end;
  KillCore;
  Sleep(1000);
end;

// Killing the app skips its exit path, which is what turns the system proxy
// off; the executable clears a proxy left on a port nothing listens on. The
// proxy is a per-user setting, so Setup runs it as the user who started it,
// which the uninstaller cannot.
procedure ClearStaleProxy;
var
  AppPath: String;
  ResultCode: Integer;
begin
  AppPath := ExpandConstant('{app}\{{EXECUTABLE_NAME}}');
  if not FileExists(AppPath) then
    Exit;
  if IsUninstaller then
    Exec(AppPath, '--clear-stale-proxy', '', SW_HIDE, ewWaitUntilTerminated, ResultCode)
  else
    ExecAsOriginalUser(AppPath, '--clear-stale-proxy', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
end;

// The install may abort before any 0.5 executable is in place, and 0.4.x
// has no --clear-stale-proxy, so Setup clears the proxy without the app.
procedure ClearStaleProxyBeforeInstall;
var
  ResultCode: Integer;
begin
  ExtractTemporaryFile('clear_stale_proxy.ps1');
  ExecAsOriginalUser('powershell.exe', '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + ExpandConstant('{tmp}\clear_stale_proxy.ps1') + '"', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
end;

procedure ReleaseHelper;
begin
  if not HelperHeld then
    Exit;
  HelperHeld := False;
  if InstallSucceeded then
    RunHidden('sc.exe', 'config "' + HelperService + '" start= demand')
  else if HelperStartMode = 2 then
    RunHidden('sc.exe', 'config "' + HelperService + '" start= auto')
  else
    RunHidden('sc.exe', 'config "' + HelperService + '" start= demand');
  if not InstallSucceeded then
    RunHidden('sc.exe', 'start "' + HelperService + '"');
end;

function IsAppInstalled(): Boolean;
var
  UninstallKey: String;
begin
  UninstallKey := 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{{APP_ID}}_is1';
  Result := RegKeyExists(HKEY_LOCAL_MACHINE, UninstallKey) or
            RegKeyExists(HKEY_CURRENT_USER, UninstallKey);
end;

function IsUpgradeInstallation(): Boolean;
begin
  Result := IsUpgrade;
end;

function GetInstalledVersion(): String;
var
  UninstallKey: String;
  Version: String;
begin
  Result := '';
  UninstallKey := 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{{APP_ID}}_is1';
  if RegQueryStringValue(HKEY_LOCAL_MACHINE, UninstallKey, 'DisplayVersion', Version) then
    Result := Version
  else if RegQueryStringValue(HKEY_CURRENT_USER, UninstallKey, 'DisplayVersion', Version) then
    Result := Version;
end;

// 0.4.x registered under upstream FlClash's AppId, so only an entry that
// names FlClashX is ours.
function FindLegacyInstall(Root: Integer): Boolean;
var
  Name: String;
begin
  Result := RegQueryStringValue(Root, LegacyUninstallKey, 'DisplayName', Name) and
            (Pos('FlClashX', Name) = 1) and
            RegQueryStringValue(Root, LegacyUninstallKey, 'InstallLocation', LegacyDir);
  if Result then
  begin
    LegacyRoot := Root;
    LegacyDir := RemoveBackslashUnlessRoot(LegacyDir);
  end;
end;

function HasLegacyInstall(): Boolean;
begin
  Result := LegacyDir <> '';
end;

function LegacyVaultPath(): String;
begin
  Result := AddBackslash(ExpandConstant('{app}')) + LegacyVault;
end;

// A file of the previous install is moved into the vault, never deleted: if
// this upgrade is rolled back, the uninstaller that knows how to take the old
// files away is still there. The suffix keeps an .exe from being started by a
// double click, and the loop keeps a second upgrade from overwriting the copy
// the first one kept.
function PreserveFile(const Path: String): Boolean;
var
  Base: String;
  Dest: String;
  Attempt: Integer;
begin
  Result := True;
  if not FileExists(Path) then
    Exit;
  if not ForceDirectories(LegacyVaultPath()) then
  begin
    Result := False;
    Exit;
  end;
  Base := AddBackslash(LegacyVaultPath()) + ExtractFileName(Path) + RetiredSuffix;
  Dest := Base;
  Attempt := 1;
  while FileExists(Dest) and (Attempt < 100) do
  begin
    Dest := Base + IntToStr(Attempt);
    Attempt := Attempt + 1;
  end;
  Result := (not FileExists(Dest)) and RenameFile(Path, Dest);
  if Result then
    Log('preserved ' + Path + ' as ' + Dest)
  else
    Log('could not preserve ' + Path);
end;

// What was retired, from where, and the entry it was registered under: enough
// to put the previous install back without this installer's source.
function WriteRestoreNote(const Uninstaller: String): Boolean;
var
  Note: String;
  Value: String;
begin
  Note := 'Files of the previous installation, kept by the Portal setup instead' + #13#10 +
          'of being deleted. An upgrade that has to be rolled back can still use them.' + #13#10 + #13#10 +
          'Original uninstaller: ' + Uninstaller + #13#10 +
          'Registry key: ' + LegacyUninstallKey + #13#10;
  if RegQueryStringValue(LegacyRoot, LegacyUninstallKey, 'DisplayName', Value) then
    Note := Note + 'DisplayName: ' + Value + #13#10;
  if RegQueryStringValue(LegacyRoot, LegacyUninstallKey, 'DisplayVersion', Value) then
    Note := Note + 'DisplayVersion: ' + Value + #13#10;
  if RegQueryStringValue(LegacyRoot, LegacyUninstallKey, 'Publisher', Value) then
    Note := Note + 'Publisher: ' + Value + #13#10;
  if RegQueryStringValue(LegacyRoot, LegacyUninstallKey, 'InstallLocation', Value) then
    Note := Note + 'InstallLocation: ' + Value + #13#10;
  Note := Note + #13#10 +
          'Every file here ends in ' + RetiredSuffix + '; drop the suffix to use it' + #13#10 +
          'again. The service entry ' + LegacyHelperService + ' was removed from the' + #13#10 +
          'SCM, and the uninstall entry above from the registry. The rest of the' + #13#10 +
          'previous version is also preserved in the verified upgrade snapshot.' + #13#10;
  Result := SaveStringToFile(AddBackslash(LegacyVaultPath()) + RestoreNote, Note, False);
end;

function ExportLegacyUninstallKey: Boolean;
var
  RootName: String;
  ExportPath: String;
  RegView: String;
begin
  if LegacyRoot = HKEY_CURRENT_USER then
  begin
    RootName := 'HKCU';
    RegView := '';
  end
  else
  begin
    RootName := 'HKLM';
    if LegacyRoot = HKEY_LOCAL_MACHINE_32 then
      RegView := ' /reg:32'
    else
      RegView := ' /reg:64';
  end;
  ExportPath := AddBackslash(LegacyVaultPath()) + 'legacy-uninstall.reg';
  Result := (RunHidden('reg.exe', 'export "' + RootName + '\' + LegacyUninstallKey + '" "' + ExportPath + '" /y' + RegView) = 0) and FileExists(ExportPath);
end;

// The old uninstaller would remove the new files and offer to delete the user
// data both versions share, so its entry goes without running it, and its files
// and the Helper of the old install are kept in the vault instead of deleted.
procedure RetireLegacyInstall;
var
  Uninstaller: String;
  RawUninstaller: String;
  EndQuote: Integer;
  ExeEnd: Integer;
  NetCode, DeleteCode: Integer;
begin
  if not HasLegacyInstall or (CompareText(LegacyDir, ExpandConstant('{app}')) <> 0) then
    Exit;
  if not ForceDirectories(LegacyVaultPath()) then
    RaiseException('Cannot create the legacy backup directory');
  if not RegQueryStringValue(LegacyRoot, LegacyUninstallKey, 'UninstallString', RawUninstaller) then
    RaiseException('Legacy uninstall registration has no UninstallString');
  if (Length(RawUninstaller) > 0) and (RawUninstaller[1] = '"') then
  begin
    EndQuote := Pos('"', Copy(RawUninstaller, 2, Length(RawUninstaller))) + 1;
    if EndQuote <= 1 then
      RaiseException('Malformed legacy UninstallString');
    Uninstaller := Copy(RawUninstaller, 2, EndQuote - 2);
  end
  else
  begin
    ExeEnd := Pos('.exe', Lowercase(RawUninstaller));
    if ExeEnd = 0 then
      RaiseException('Malformed legacy UninstallString');
    Uninstaller := Copy(RawUninstaller, 1, ExeEnd + 3);
  end;
  if (CompareText(ExtractFileDir(Uninstaller), LegacyDir) <> 0) or
     (Pos('unins', Lowercase(ExtractFileName(Uninstaller))) <> 1) or
     not FileExists(Uninstaller) then
    RaiseException('Legacy uninstaller is missing or outside the registered directory');
  if not ExportLegacyUninstallKey or not WriteRestoreNote(Uninstaller) then
    RaiseException('Cannot preserve the complete legacy uninstall registration');
  if CompareText(Uninstaller, ExpandConstant('{uninstallexe}')) <> 0 then
  begin
    if not PreserveFile(Uninstaller) or
       not PreserveFile(ChangeFileExt(Uninstaller, '.dat')) or
       not PreserveFile(ChangeFileExt(Uninstaller, '.msg')) then
      RaiseException('Cannot preserve the legacy uninstaller');
  end;
  if ServiceOwnedBy(LegacyHelperService, LegacyDir) then
  begin
    RunHidden('sc.exe', 'config "' + LegacyHelperService + '" start= disabled');
    if not StopOwnedService(LegacyHelperService, 30, NetCode) then
      RaiseException('Cannot stop the legacy Helper (service ' + LegacyHelperService +
        ', net stop exit ' + IntToStr(NetCode) + ')');
    DeleteCode := RunHidden('sc.exe', 'delete "' + LegacyHelperService + '"');
    if not WaitServiceRemoved(LegacyHelperService, 30) then
      RaiseException('Cannot retire the legacy Helper service (service ' + LegacyHelperService +
        ', sc delete exit ' + IntToStr(DeleteCode) + ')');
    StopOwnedProcess(LegacyHelperService + '.exe', LegacyDir);
    if not PreserveFile(AddBackslash(LegacyDir) + LegacyHelperService + '.exe') then
      RaiseException('Cannot preserve the legacy Helper');
  end;
  // The 0.4.x application binary must not stay runnable beside Portal.exe; it
  // is renamed into the vault, never deleted.
  if FileExists(AddBackslash(LegacyDir) + 'FlClashX.exe') then
    if not PreserveFile(AddBackslash(LegacyDir) + 'FlClashX.exe') then
      RaiseException('Cannot preserve the legacy application executable');
  if not RegDeleteKeyIncludingSubkeys(LegacyRoot, LegacyUninstallKey) then
    RaiseException('Cannot retire the legacy uninstall registration');
end;

// The snapshot is outside {app}, so [Files] and the new uninstaller cannot
// overwrite it. The PowerShell script validates every copied file by hash and
// exports the entire uninstall and service registry keys before returning 0.
function SnapshotInstalledVersion: String;
var
  InstalledDir: String;
  Candidate: String;
  Attempt: Integer;
  ResultCode: Integer;
  Args: String;
begin
  Result := '';
  if RegKeyExists(HKEY_LOCAL_MACHINE, InstalledUninstallKey) then
  begin
    if not RegQueryStringValue(HKEY_LOCAL_MACHINE, InstalledUninstallKey, 'InstallLocation', InstalledDir) then
    begin
      Result := 'Installed Portal has no InstallLocation; setup cannot safely upgrade it.';
      Exit;
    end;
    InstalledDir := RemoveBackslashUnlessRoot(InstalledDir);
    if CompareText(InstalledDir, RemoveBackslashUnlessRoot(ExpandConstant('{app}'))) <> 0 then
    begin
      Result := 'Selected directory differs from the registered Portal installation.';
      Exit;
    end;
  end
  else if HasLegacyInstall and (CompareText(LegacyDir, RemoveBackslashUnlessRoot(ExpandConstant('{app}'))) = 0) then
    InstalledDir := RemoveBackslashUnlessRoot(LegacyDir)
  else
  begin
    if FileExists(AddBackslash(ExpandConstant('{app}')) + 'Portal.exe') or
       FileExists(AddBackslash(ExpandConstant('{app}')) + 'unins000.exe') then
      Result := 'Selected directory contains an unregistered installation; setup will not overwrite it.';
    Exit;
  end;
  if (InstalledDir = '') or (Copy(InstalledDir, Length(InstalledDir), 1) = '\') then
  begin
    Result := 'Installed Portal points to a drive root; setup cannot safely upgrade it.';
    Exit;
  end;
  if not DirExists(InstalledDir) then
  begin
    Result := 'The registered installation directory does not exist.';
    Exit;
  end;
  Candidate := AddBackslash(ExpandConstant('{commonappdata}')) + 'PortalDuo\upgrade-backups\' +
    GetDateTimeString('yyyymmddhhnnss', '-', ':');
  SnapshotVault := Candidate;
  Attempt := 1;
  while DirExists(SnapshotVault) and (Attempt < 1000) do
  begin
    SnapshotVault := Candidate + '-' + IntToStr(Attempt);
    Attempt := Attempt + 1;
  end;
  if DirExists(SnapshotVault) then
  begin
    Result := 'Cannot allocate a unique backup directory.';
    Exit;
  end;
  ExtractTemporaryFile('upgrade_snapshot.ps1');
  ExtractTemporaryFile('restore_snapshot.ps1');
  Args := '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' +
    ExpandConstant('{tmp}\upgrade_snapshot.ps1') + '" -Source "' + InstalledDir +
    '" -Vault "' + SnapshotVault + '" -UninstallKey "' + InstalledUninstallKey +
    '" -LegacyKey "' + LegacyUninstallKey + '" -ServiceName "' + HelperService +
    '" -LegacyServiceName "' + LegacyHelperService + '" -PreviousServiceName "' +
    PreviousHelperService + '" -ExecutableName "{{EXECUTABLE_NAME}}" -RestoreScript "' +
    ExpandConstant('{tmp}\restore_snapshot.ps1') + '"';
  if not Exec('powershell.exe', Args, '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
    Result := 'Cannot start the upgrade snapshot'
  else if ResultCode <> 0 then
    Result := 'Upgrade snapshot failed; see the backup directory and setup log'
  else if not FileExists(AddBackslash(SnapshotVault) + 'COMPLETE.txt') then
    Result := 'Upgrade snapshot did not pass verification';
  if Result <> '' then
    Log(Result + ': ' + SnapshotVault)
  else
    Log('Verified previous installation snapshot: ' + SnapshotVault);
end;

// The [Files] wildcard is what puts the Helper in place, so a payload that
// shipped without it installs an app whose Helper never starts. Setup cannot
// repair that, but its log says which file was missing.
procedure NoteHelperPayload;
var
  Helper: String;
begin
  Helper := AddBackslash(ExpandConstant('{app}')) + HelperService + '.exe';
  if FileExists(Helper) then
    Log('Helper payload: ' + Helper)
  else
    Log('WARNING: payload has no ' + HelperService + '.exe; the Helper will not start');
end;

function InitializeSetup(): Boolean;
begin
  if AdoptLegacy and not FindLegacyInstall(HKEY_LOCAL_MACHINE) and not FindLegacyInstall(HKEY_LOCAL_MACHINE_32) then
    FindLegacyInstall(HKEY_CURRENT_USER);
  IsUpgrade := IsAppInstalled();
  if IsUpgrade then
    PreviousVersion := GetInstalledVersion()
  else if HasLegacyInstall then
  begin
    IsUpgrade := True;
    RegQueryStringValue(LegacyRoot, LegacyUninstallKey, 'DisplayVersion', PreviousVersion);
  end;
  Result := True;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := SnapshotInstalledVersion;
  if Result <> '' then
    Exit;
  ShutDownApp;
  RetirePreviousHelper;
  if HasLegacyInstall and (CompareText(LegacyDir, ExpandConstant('{app}')) = 0) then
    StopOwnedProcess('FlClashX.exe', LegacyDir);
  if ServiceOwnedBy(HelperService, ExpandConstant('{app}')) and not HelperHeld then
  begin
    Result := 'Cannot disable the installed Helper before replacing its executable.';
    Exit;
  end;
  if ServiceOwnedBy(HelperService, ExpandConstant('{app}')) and
     not ServiceStopped(HelperService) then
  begin
    Result := 'The installed Helper did not stop; no files have been replaced.';
    Exit;
  end;
  ClearStaleProxyBeforeInstall;
  Result := '';
end;

procedure DeinitializeSetup();
var
  ResultCode: Integer;
begin
  if (SnapshotVault <> '') and not InstallSucceeded and
     FileExists(AddBackslash(SnapshotVault) + 'COMPLETE.txt') then
  begin
    Log('Restoring previous installation after incomplete setup: ' + SnapshotVault);
    if Exec('powershell.exe', '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' +
      ExpandConstant('{tmp}\restore_snapshot.ps1') + '" -Vault "' + SnapshotVault + '"',
      '', SW_HIDE, ewWaitUntilTerminated, ResultCode) and (ResultCode = 0) then
      HelperHeld := False
    else
      Log('Automatic restore failed; use restore_snapshot.ps1 in ' + SnapshotVault);
  end;
  ReleaseHelper;
end;

procedure InitializeWizard();
begin
  if HasLegacyInstall and not IsAppInstalled() then
    WizardForm.DirEdit.Text := LegacyDir;
  if IsUpgrade then
  begin
    WizardForm.Caption := '{{DISPLAY_NAME}} - ' + CustomMessage('Upgrade');
    if PreviousVersion <> '' then
      WizardForm.WelcomeLabel2.Caption :=
        FmtMessage(CustomMessage('InstalledVersion'), [PreviousVersion]) + #13#10 + #13#10 +
        FmtMessage(CustomMessage('WillInstall'), ['{{APP_VERSION}}']) + #13#10 + #13#10 +
        CustomMessage('ContinueHint')
    else
      WizardForm.WelcomeLabel2.Caption :=
        CustomMessage('InstalledUnknown') + #13#10 + #13#10 +
        FmtMessage(CustomMessage('WillInstall'), ['{{APP_VERSION}}']) + #13#10 + #13#10 +
        CustomMessage('ContinueHint');
  end;
end;

function UpdateReadyMemo(Space, NewLine, MemoUserInfoInfo, MemoDirInfo, MemoTypeInfo,
  MemoComponentsInfo, MemoGroupInfo, MemoTasksInfo: String): String;
begin
  if IsUpgrade then
  begin
    Result := CustomMessage('Upgrade') + NewLine;
    if PreviousVersion <> '' then
      Result := Result + FmtMessage(CustomMessage('CurrentVersion'), [PreviousVersion]) + NewLine;
    Result := Result + FmtMessage(CustomMessage('NewVersion'), ['{{APP_VERSION}}']) + NewLine + NewLine;
  end
  else
    Result := CustomMessage('FreshInstall') + NewLine + NewLine;
  if MemoDirInfo <> '' then
    Result := Result + MemoDirInfo + NewLine + NewLine;
  if MemoGroupInfo <> '' then
    Result := Result + MemoGroupInfo + NewLine + NewLine;
  if MemoTasksInfo <> '' then
    Result := Result + MemoTasksInfo + NewLine;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
  begin
    SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, 0, 0);
    ClearStaleProxy;
    NoteHelperPayload;
    RetireLegacyInstall;
    InstallSucceeded := True;
    ReleaseHelper;
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  case CurUninstallStep of
    usUninstall:
    begin
      ShutDownApp;
      ClearStaleProxy;
      RunHidden('sc.exe', 'delete "' + HelperService + '"');
      RunHidden('sc.exe', 'delete "' + PreviousHelperService + '"');
    end;
    usPostUninstall:
    begin
      if DirExists(ExpandConstant('{userappdata}\{{USER_DATA_DIR}}')) then
      begin
        if MsgBox(CustomMessage('RemoveUserData'), mbConfirmation, MB_YESNO) = IDYES then
          DelTree(ExpandConstant('{userappdata}\{{USER_DATA_DIR}}'), True, True, True);
      end;
    end;
  end;
end;

[Languages]
{{LANGUAGES}}

[CustomMessages]
english.Upgrade=Upgrade
english.FreshInstall=New installation
english.InstalledVersion=Version %1 is installed.
english.InstalledUnknown=An installed version was found.
english.WillInstall=Setup will install version %1.
english.ContinueHint=Click Next to continue the upgrade, or Cancel to exit.
english.CurrentVersion=Current version: %1
english.NewVersion=New version: %1
english.RemoveUserData=Remove the application's user data?
russian.Upgrade=Обновление
russian.FreshInstall=Новая установка
russian.InstalledVersion=Обнаружена установленная версия %1.
russian.InstalledUnknown=Обнаружена установленная версия программы.
russian.WillInstall=Программа установит версию %1.
russian.ContinueHint=Нажмите «Далее», чтобы продолжить обновление, или «Отмена», чтобы выйти.
russian.CurrentVersion=Текущая версия: %1
russian.NewVersion=Новая версия: %1
russian.RemoveUserData=Удалить пользовательские данные программы?
chineseSimplified.Upgrade=升级
chineseSimplified.FreshInstall=全新安装
chineseSimplified.InstalledVersion=已安装版本 %1。
chineseSimplified.InstalledUnknown=检测到已安装的版本。
chineseSimplified.WillInstall=安装程序将安装版本 %1。
chineseSimplified.ContinueHint=点击“下一步”继续升级，或点击“取消”退出。
chineseSimplified.CurrentVersion=当前版本：%1
chineseSimplified.NewVersion=新版本：%1
chineseSimplified.RemoveUserData=是否删除应用程序的用户数据？

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: checkedonce; Check: not IsUpgradeInstallation

[Files]
Source: "{{SOURCE_DIR}}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{{CLEAR_PROXY_SCRIPT}}"; Flags: dontcopy
Source: "{{UPGRADE_SNAPSHOT_SCRIPT}}"; Flags: dontcopy
Source: "{{RESTORE_SNAPSHOT_SCRIPT}}"; Flags: dontcopy

[Icons]
Name: "{autoprograms}\{{DISPLAY_NAME}}"; Filename: "{app}\{{EXECUTABLE_NAME}}"
Name: "{autodesktop}\{{DISPLAY_NAME}}"; Filename: "{app}\{{EXECUTABLE_NAME}}"; Tasks: desktopicon

[Run]
Filename: "{app}\{{EXECUTABLE_NAME}}"; Description: "{cm:LaunchProgram,{{DISPLAY_NAME}}}"; Flags: {{RUN_FLAGS}} nowait postinstall skipifsilent
