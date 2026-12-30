; The installer: for one person, without the rights of an administrator, and with a single press.
; tool/build_windows.ps1 makes it with Inno Setup (https://jrsoftware.org/isinfo.php).
; Names what is installed the same way as CMakeLists.txt does.
#define Id "org.everyfin"
#define Name "Everyfin"
#if Suffix != ""
  #define Id Id + "." + Suffix
  #define Name Name + " (" + Suffix + ")"
#endif

[Setup]
AppId={#Id}
AppName={#Name}
AppVersion={#Version}
AppVerName={#Name}
AppPublisher={#Name}
AppPublisherURL=https://github.com/ungodlyhour/everyfin
VersionInfoVersion={#Version}
VersionInfoOriginalFileName={#Id}-inno-setup.exe
SetupArchitecture=x64
PrivilegesRequired=lowest
MinVersion=10.0.17763
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DefaultDirName={autopf}\{#Name}
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
WizardStyle=modern dynamic
SetupIconFile=runner\icons\sunset.ico
UninstallDisplayIcon={app}\everyfin.exe
Compression=lzma2/max
SolidCompression=yes
; A copy that runs is told to go, and tells the server where someone stopped first.
CloseApplications=force
RestartApplications=no

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"

[CustomMessages]
RemoveSettings=Do you also want to delete your settings, and sign everyone out of Everyfin on this computer?%n%nIf you keep them, everything is as it was when you install it again.

[InstallDelete]
; Files that this version no longer has.
Type: filesandordirs; Name: "{app}\data"
Type: filesandordirs; Name: "{app}\licences"
Type: files; Name: "{app}\*.dll"

[Files]
Source: "{#Bundle}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
#if Suffix == ""
Source: "{#Bundle}\..\..\update\Release\everyfin-update.exe"; DestDir: "{app}\data"; Flags: ignoreversion
#endif

[Icons]
Name: "{autoprograms}\{#Name}"; Filename: "{app}\everyfin.exe"; AppUserModelID: "{#Id}"

#if Suffix == ""
[Registry]
; Another app opens a title with such an address, see docs/addresses.md.
Root: HKCU; Subkey: "Software\Classes\everyfin"; ValueType: string; ValueData: "URL:{#Name}"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\everyfin"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKCU; Subkey: "Software\Classes\everyfin\shell\open\command"; ValueType: string; ValueData: """{app}\everyfin.exe"" ""%1"""
#endif

[Run]
Filename: "{app}\everyfin.exe"; Description: "{cm:LaunchProgram,{#Name}}"; Flags: nowait postinstall skipifsilent

[Code]
const
  WM_CLOSE = $0010;
  { Longer than the app itself takes before it gives up. }
  Patience = 8000;
  Step = 100;

#if Suffix == ""
  UpdatePrefix = '.everyfin-update-';
  RunOnceKey = 'Software\Microsoft\Windows\CurrentVersion\RunOnce';
  RepairPrefix = '!{#Id}.repair.';

var
  Turn: THandle;

function OpenTurn(Attributes: NativeInt; Owner: BOOL; Name: String): THandle;
  external 'CreateMutexW@kernel32.dll stdcall setuponly';
function WaitForTurn(Mutex: THandle; Milliseconds: DWORD): DWORD;
  external 'WaitForSingleObject@kernel32.dll stdcall setuponly';
function ReleaseTurn(Mutex: THandle): BOOL;
  external 'ReleaseMutex@kernel32.dll stdcall setuponly';
function CloseTurn(Mutex: THandle): BOOL;
  external 'CloseHandle@kernel32.dll stdcall setuponly';
function RemoveMarker(Name: String): BOOL;
  external 'DeleteFileW@kernel32.dll stdcall setuponly';

{ A command already on its way at sign-in checks the marker after taking the same mutex. }
procedure CancelRepairs;
var
  Folder: TFindRec;
  App, Value: String;
  Error: Integer;
begin
  App := AddBackslash(ExpandConstant('{app}'));
  if FindFirst(App + UpdatePrefix + '*', Folder) then
  try
    repeat
      if (Folder.Attributes and (FILE_ATTRIBUTE_DIRECTORY or FILE_ATTRIBUTE_REPARSE_POINT)) = FILE_ATTRIBUTE_DIRECTORY then
      begin
        if not RemoveMarker(App + Folder.Name + '\restoring') then
        begin
          Error := DLLGetLastError;
          if Error <> 2 then RaiseException(SysErrorMessage(Error));
        end;
        Value := RepairPrefix + Copy(Folder.Name, Length(UpdatePrefix) + 1, Length(Folder.Name));
        RegDeleteValue(HKCU, RunOnceKey, Value);
      end;
    until not FindNext(Folder);
  finally
    FindClose(Folder);
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Status: DWORD;
begin
  { During an update the helper owns the mutex and still needs its repair command. }
  if ExpandConstant('{param:UPDATE|}') <> '' then Exit;
  if CurStep = ssInstall then
  begin
    Turn := OpenTurn(0, False, '{#Id}');
    if Turn = 0 then RaiseException(SysErrorMessage(DLLGetLastError));
    Status := WaitForTurn(Turn, 0);
    if Status = 258 then  { WAIT_TIMEOUT }
    begin
      PostMessage(FindWindowByClassName('{#Id}'), WM_CLOSE, 0, 0);
      Status := WaitForTurn(Turn, Patience);
    end;
    if (Status <> 0) and (Status <> 128) then RaiseException(SysErrorMessage(170));  { ERROR_BUSY }
    CancelRepairs;
  end
  else if (CurStep = ssPostInstall) and (Turn <> 0) then
  begin
    ReleaseTurn(Turn);
    CloseTurn(Turn);
    Turn := 0;
  end;
end;
#endif

{ Only the installer can have Windows do this, so when removing the app it is done here. }
procedure CloseApp;
var
  Waited: Integer;
begin
  PostMessage(FindWindowByClassName('{#Id}'), WM_CLOSE, 0, 0);
  Waited := 0;
  while CheckForMutexes('{#Id}') and (Waited < Patience) do
  begin
    Sleep(Step);
    Waited := Waited + Step;
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  { Only now has it been asked whether it really should go. }
  if CurUninstallStep = usUninstall then
    CloseApp;
  if (CurUninstallStep = usPostUninstall) and not UninstallSilent
    and (MsgBox(CustomMessage('RemoveSettings'), mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES) then
    DelTree(ExpandConstant('{localappdata}\{#Id}'), True, True, True);
end;
