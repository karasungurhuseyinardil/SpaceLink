; SpaceLink Host setup (Inno Setup 6). Built by host\tools\build-installer.ps1, which
; publishes a self-contained host (no .NET install needed on the target PC) and passes:
;   /DAppVersion=<x.y.z>  /DSourceDir=<publish folder>  /DOutputDir=<folder for the setup exe>
;
; Installs per user, without administrator rights, into the same folder as
; install-host.ps1, so either one updates the other. Settings, paired devices and the
; certificate live outside the install folder (%APPDATA%\SpaceLink and the user's
; certificate store) and survive updates and uninstalling.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #error SourceDir is required (the dotnet publish output)
#endif
#ifndef OutputDir
  #define OutputDir "..\dist"
#endif

#define AppName "SpaceLink Host"
#define AppExe "SpaceLink.Host.App.exe"

[Setup]
AppId={{12028482-41AF-4354-9A0E-94DD6654CAFE}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=SpaceLink
VersionInfoVersion={#AppVersion}
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableDirPage=yes
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.19041
OutputDir={#OutputDir}
OutputBaseFilename=SpaceLinkHost-Setup-{#AppVersion}
SetupIconFile=..\src\SpaceLink.Host.App\Assets\app.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
ShowLanguageDialog=auto

[Languages]
Name: "tr"; MessagesFile: "compiler:Languages\Turkish.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[CustomMessages]
tr.AutostartTask=SpaceLink Host Windows ile başlasın (bildirim alanında, pencere açmadan)
en.AutostartTask=Start SpaceLink Host with Windows (in the notification area, no window)
tr.LaunchHost=SpaceLink Host'u şimdi aç
en.LaunchHost=Open SpaceLink Host now

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "autostart"; Description: "{cm:AutostartTask}"

[Files]
; Whole publish folder: the host, its runtime, the web client (web\) and the
; virtual display driver package (drivers\).
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"; Tasks: desktopicon

[Registry]
; Same entry the host's own "Start with Windows" switch writes (Autostart in SystemIntegration.cs).
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "{#AppName}"; \
  ValueData: """{app}\{#AppExe}"" --background"; Flags: uninsdeletevalue; Tasks: autostart

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchHost}"; Flags: nowait postinstall skipifsilent

[Code]
// The host keeps running in the notification area; close it so its files can be
// replaced or removed. Connected devices reconnect by themselves after an update.
procedure StopHost();
var
  Code: Integer;
begin
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /IM {#AppExe}', '', SW_HIDE, ewWaitUntilTerminated, Code);
  Sleep(1000);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  StopHost();
  Result := '';
end;

function InitializeUninstall(): Boolean;
begin
  StopHost();
  Result := True;
end;
