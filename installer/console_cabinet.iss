; Console Cabinet installer (Inno Setup 6). Built by the Release workflow:
;   iscc /DAppVersion=1.2.3 installer\console_cabinet.iss
; Installs for the current user only, so it never asks for administrator rights.
; The in-app updater runs the next version's setup with /VERYSILENT; the
; [Run] entry below starts the app again afterwards.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#define AppName "Console Cabinet"
#define AppExe "console_cabinet.exe"
#define BuildDir "..\build\windows\x64\runner\Release"

[Setup]
; Never change AppId: it ties updates and the uninstaller to earlier installs.
AppId={{96F9FE03-95ED-4155-B3FA-A3DCAD9D6DBA}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppName}
AppPublisherURL=https://github.com/GetHorizontal63/console_cabinet
AppSupportURL=https://github.com/GetHorizontal63/console_cabinet/issues
AppUpdatesURL=https://github.com/GetHorizontal63/console_cabinet/releases
VersionInfoVersion={#AppVersion}
VersionInfoProductName={#AppName}
VersionInfoDescription={#AppName} Setup
DefaultDirName={localappdata}\Programs\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
DisableDirPage=auto
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
LicenseFile=..\LICENSE
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
OutputDir=..\dist
OutputBaseFilename=ConsoleCabinet-windows-setup
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
; Close a running copy before replacing its files, and don't restart it here
; (the [Run] entry does that once the files are in place).
CloseApplications=force
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[InstallDelete]
; Files a previous version shipped but this one doesn't.
Type: filesandordirs; Name: "{app}\data"

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
; Interactive install: offer to start the app on the last page.
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
; Silent install from the in-app updater: start the new version straight away.
Filename: "{app}\{#AppExe}"; Flags: nowait; Check: WizardSilent

; Settings, the RomM sign-in and installed emulators live outside {app} and
; are left alone by the uninstaller.
