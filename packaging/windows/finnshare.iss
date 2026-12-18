; FinnShare-Setup.exe: per-user install, no admin rights (Inno Setup 6).
;   iscc /DAppVersion=0.2.1 packaging\windows\finnshare.iss   (after building dist\FinnShare.exe
;   and build\mirror, the screen mirroring engine: packaging\windows\make_mirror_pack.py)
; The "Send to" shortcut and the Run value have the same names as in
; src/finnshare/winshell.py, so the tray menu and the installer switch the same entries.
; The firewall rule is per machine: the "firewall" task asks Windows once for admin
; rights (FinnShare.exe --allow-network); everything else stays per user.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#define RunKey "Software\Microsoft\Windows\CurrentVersion\Run"
#define FirewallRule "Handshake (local network)"

[Setup]
AppId={{10B10BCF-89B1-4852-A0E7-0464EA70C45A}
AppName=Handshake
AppVersion={#AppVersion}
AppPublisher=Handshake
AppPublisherURL=https://github.com/Finn-Technologies/Share
DefaultDirName={localappdata}\Programs\FinnShare
DisableDirPage=yes
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
LicenseFile=..\..\LICENSE
UninstallDisplayIcon={app}\FinnShare.exe
OutputDir=..\..\dist
OutputBaseFilename=FinnShare-Setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
; The tray app has no window: close it for updates and uninstalling.
CloseApplications=force
RestartApplications=no

[Tasks]
Name: sendto; Description: "Show Handshake in Explorer's ""Send to"" menu"
Name: autostart; Description: "Start Handshake with Windows"
Name: firewall; Description: "Let phones on my Wi-Fi reach Handshake (Windows asks for permission once)"
Name: desktopicon; Description: "Desktop shortcut"; Flags: unchecked

[Files]
Source: "..\..\dist\FinnShare.exe"; DestDir: "{app}"; Flags: ignoreversion
; AirPlay screen mirroring: doubletake and its private GStreamer (win_mirror.py).
Source: "..\..\build\mirror\*"; DestDir: "{app}\mirror"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{userprograms}\Handshake"; Filename: "{app}\FinnShare.exe"
Name: "{usersendto}\Handshake"; Filename: "{app}\FinnShare.exe"; Tasks: sendto
Name: "{userdesktop}\Handshake"; Filename: "{app}\FinnShare.exe"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "{#RunKey}"; ValueType: string; ValueName: "Handshake"; \
  ValueData: """{app}\FinnShare.exe"" --no-browser"; Flags: uninsdeletevalue; Tasks: autostart

[Run]
Filename: "{app}\FinnShare.exe"; Description: "Start Handshake"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; Also switched on later from the tray menu.
Type: files; Name: "{usersendto}\Handshake.lnk"
Type: files; Name: "{usersendto}\FinnShare.lnk"

[Code]
procedure CurStepChanged(CurStep: TSetupStep);
var
  ResultCode: Integer;
begin
  { ShellExec instead of [Run]: saying "No" to the admin prompt is no error,
    Handshake then offers it again in its window. }
  if (CurStep = ssPostInstall) and WizardIsTaskSelected('firewall') then
    ShellExec('runas', ExpandConstant('{app}\FinnShare.exe'), '--allow-network', '',
              SW_HIDE, ewWaitUntilTerminated, ResultCode);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  ResultCode: Integer;
begin
  if CurUninstallStep = usUninstall then
    { Added by the installer or by Handshake itself; needs admin rights to go. }
    ShellExec('runas', ExpandConstant('{sys}\netsh.exe'),
              'advfirewall firewall delete rule name="{#FirewallRule}"', '',
              SW_HIDE, ewWaitUntilTerminated, ResultCode);
  { The tray menu may have added it without the installer task. }
  if CurUninstallStep = usPostUninstall then
    RegDeleteValue(HKEY_CURRENT_USER, '{#RunKey}', 'Handshake');
    RegDeleteValue(HKEY_CURRENT_USER, '{#RunKey}', 'FinnShare');
end;
