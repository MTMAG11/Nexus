; Nexus for Windows, for this person only: no administrator is asked, and the student's work (%LOCALAPPDATA%\Nexus) stays when the program is removed.
#ifndef V
  #define V "0.0.0"
#endif
[Setup]
AppId={{6C0B8E0E-5B43-4B0B-9E5F-7A5E2D1C9A41}
AppName=Nexus
AppVersion={#V}
AppPublisher=Nexus
DefaultDirName={localappdata}\Programs\Nexus
DisableProgramGroupPage=yes
DisableDirPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.19041
OutputDir=dist
OutputBaseFilename=Nexus-Windows-{#V}-setup
SetupIconFile=Assets\nexus.ico
UninstallDisplayIcon={app}\Nexus.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=force
RestartApplications=no
[Files]
Source: "dist\Nexus\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion
[InstallDelete]
Type: filesandordirs; Name: "{app}\Art"
Type: filesandordirs; Name: "{app}\Extension"
[Icons]
Name: "{userprograms}\Nexus"; Filename: "{app}\Nexus.exe"; AppUserModelID: "Nexus.Student"
[Run]
Filename: "{app}\Nexus.exe"; Description: "Open Nexus"; Flags: nowait postinstall skipifsilent
Filename: "{app}\Nexus.exe"; Flags: nowait; Check: Again
[UninstallRun]
Filename: "{app}\Nexus.exe"; Parameters: "--quit"; RunOnceId: "quit"; Flags: runhidden
Filename: "{app}\Nexus.exe"; Parameters: "--leave"; RunOnceId: "leave"; Flags: runhidden
[Code]
{ An update started from Nexus opens it again. }
function Again: Boolean;
begin
  Result := WizardSilent and (ExpandConstant('{param:AGAIN|0}') = '1');
end;
{ A Nexus that is open, perhaps only beside the clock, is asked to end: it finishes what it was writing. }
function PrepareToInstall(var NeedsRestart: Boolean): String;
var R: Integer;
begin
  if FileExists(ExpandConstant('{app}\Nexus.exe')) then Exec(ExpandConstant('{app}\Nexus.exe'), '--quit', '', SW_HIDE, ewWaitUntilTerminated, R);
  Result := '';
end;
