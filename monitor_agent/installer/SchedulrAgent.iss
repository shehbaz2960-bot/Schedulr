; Schedulr Windows Agent - per-user installer.
; Run prepare_installer.py before compiling this script in Inno Setup.
[Setup]
AppId={{0B8F20A2-65F9-4B0E-8A5D-1D2FE73E1A5C}
AppName=Schedulr Windows Agent
AppVersion=1.0.0
AppPublisher=Schedulr
DefaultDirName={localappdata}\Programs\SchedulrAgent
DefaultGroupName=Schedulr
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\release
OutputBaseFilename=SchedulrAgent-Setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayIcon={app}\SchedulrAgent.exe
CloseApplications=yes
RestartApplications=no

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Shortcuts:"
Name: "startupicon"; Description: "Open the agent window when I sign in to Windows (monitoring remains off until started)"; GroupDescription: "Startup:"; Flags: unchecked

[Files]
Source: "..\dist\SchedulrAgent.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\dist\installer_payload\supabase.config.json"; DestDir: "{app}"; Flags: ignoreversion
Source: "USER-GUIDE.txt"; DestDir: "{app}"; Flags: ignoreversion

[InstallDelete]
Type: files; Name: "{userstartup}\Schedulr Windows Agent.lnk"
Type: files; Name: "{userdesktop}\Schedulr Windows Agent.lnk"

[Icons]
Name: "{userprograms}\Schedulr\Schedulr Windows Agent"; Filename: "{app}\SchedulrAgent.exe"; WorkingDir: "{app}"
Name: "{userdesktop}\Schedulr Windows Agent"; Filename: "{app}\SchedulrAgent.exe"; WorkingDir: "{app}"; Tasks: desktopicon
Name: "{userstartup}\Schedulr Windows Agent"; Filename: "{app}\SchedulrAgent.exe"; WorkingDir: "{app}"; Tasks: startupicon

[Run]
Filename: "{app}\SchedulrAgent.exe"; Description: "Open Schedulr Windows Agent"; WorkingDir: "{app}"; Flags: nowait postinstall skipifsilent
