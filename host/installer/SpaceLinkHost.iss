; SpaceLink Host setup (Inno Setup 6). Built by host\tools\build-installer.ps1, which
; publishes the host and passes:
;   /DAppVersion=<x.y.z>  /DSourceDir=<publish folder>  /DOutputDir=<folder for the setup exe>
;   /DOutputName=<file name>  and, for a framework-dependent host, /DNeedsRuntime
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
; /DNeedsRuntime: the host was published framework-dependent (a small setup); setup installs the
; .NET Desktop Runtime 10 from Microsoft when the PC does not have it.
#ifndef OutputName
  #define OutputName "SpaceLinkHost-Setup-" + AppVersion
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
OutputBaseFilename={#OutputName}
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
tr.RuntimeTitle=.NET Desktop Runtime 10 indiriliyor
en.RuntimeTitle=Downloading .NET Desktop Runtime 10
tr.RuntimeText=SpaceLink Host'un çalışması için Microsoft'un .NET Desktop Runtime 10 bileşeni gerekiyor. Kurulum onu indirip kuracak; Windows bir kez yönetici onayı isteyecek.
en.RuntimeText=SpaceLink Host needs Microsoft's .NET Desktop Runtime 10. Setup downloads and installs it; Windows asks for administrator approval once.
tr.RuntimeFailed=.NET Desktop Runtime kurulamadı. https://dotnet.microsoft.com/download/dotnet/10.0 adresinden kurup kurulumu yeniden çalıştır.
en.RuntimeFailed=.NET Desktop Runtime could not be installed. Install it from https://dotnet.microsoft.com/download/dotnet/10.0 and run setup again.

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "autostart"; Description: "{cm:AutostartTask}"

[InstallDelete]
; An update replaces the whole program folder, so files of an older build (for example the .NET
; runtime of an offline setup) do not linger. Settings, devices and the certificate live elsewhere.
Type: filesandordirs; Name: "{app}\*"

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

#ifdef NeedsRuntime
const
  RuntimeUrl = 'https://aka.ms/dotnet/10.0/windowsdesktop-runtime-win-x64.exe';

var
  DownloadPage: TDownloadWizardPage;

{ Any 10.x Microsoft.WindowsDesktop.App in the machine-wide dotnet folder. }
function HasRuntime(): Boolean;
var
  Found: TFindRec;
begin
  Result := FindFirst(ExpandConstant('{commonpf64}\dotnet\shared\Microsoft.WindowsDesktop.App\10.*'), Found);
  if Result then FindClose(Found);
end;

procedure InitializeWizard;
begin
  DownloadPage := CreateDownloadPage(CustomMessage('RuntimeTitle'), CustomMessage('RuntimeText'), nil);
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if (CurPageID = wpReady) and not HasRuntime() then
  begin
    DownloadPage.Clear;
    DownloadPage.Add(RuntimeUrl, 'windowsdesktop-runtime.exe', '');
    DownloadPage.Show;
    try
      try
        DownloadPage.Download;
      except
        if not DownloadPage.AbortedByUser then
          SuppressibleMsgBox(AddPeriod(GetExceptionMessage), mbCriticalError, MB_OK, IDOK);
        Result := False;
      end;
    finally
      DownloadPage.Hide;
    end;
  end;
end;
#endif

function PrepareToInstall(var NeedsRestart: Boolean): String;
#ifdef NeedsRuntime
var
  Code: Integer;
  Installer: String;
#endif
begin
  StopHost();
  Result := '';
#ifdef NeedsRuntime
  Installer := ExpandConstant('{tmp}\windowsdesktop-runtime.exe');
  if not HasRuntime() and FileExists(Installer) then
  begin
    { The runtime installs machine-wide, so this one step asks for elevation. }
    if not ShellExec('runas', Installer, '/install /quiet /norestart', '', SW_SHOW, ewWaitUntilTerminated, Code)
       or not HasRuntime() then
      Result := CustomMessage('RuntimeFailed');
  end;
#endif
end;

function InitializeUninstall(): Boolean;
begin
  StopHost();
  Result := True;
end;
