#ifndef ReleaseVersion
  #error ReleaseVersion is required
#endif
#ifndef ReleaseBuild
  #error ReleaseBuild is required
#endif
#ifndef Payload
  #error Payload is required
#endif
#ifndef OutputFolder
  #error OutputFolder is required
#endif
#if TargetArch == "arm64"
  #define HostArchitecture "arm64"
#elif TargetArch == "x64"
  #define HostArchitecture "x64os"
#else
  #error TargetArch must be arm64 or x64
#endif

[Setup]
AppId={{A6F48F04-9FF6-4340-BF79-A5BE7F47235C}
AppName=SoftDeck Agent
AppVersion={#ReleaseVersion}
VersionInfoVersion={#ReleaseVersion}.{#ReleaseBuild}
VersionInfoProductVersion={#ReleaseVersion}
VersionInfoDescription=SoftDeck Agent Setup ({#TargetArch})
DefaultDirName={localappdata}\Programs\SoftDeck
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
MinVersion=10.0.22000
ArchitecturesAllowed={#HostArchitecture}
ArchitecturesInstallIn64BitMode={#HostArchitecture}
OutputDir={#OutputFolder}
OutputBaseFilename=SoftDeck-Windows-v{#ReleaseVersion}-{#TargetArch}-Setup
UninstallDisplayIcon={app}\SoftDeck.Windows.exe
SetupIconFile=SoftDeck.ico
CloseApplications=yes
RestartApplications=no
WizardStyle=modern
Compression=lzma2
SolidCompression=yes
#ifdef PublisherName
AppPublisher={#PublisherName}
VersionInfoCompany={#PublisherName}
#endif

[Tasks]
Name: "desktop"; Description: "Create a desktop shortcut"; Flags: unchecked

[Files]
Source: "{#Payload}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{userprograms}\SoftDeck Agent"; Filename: "{app}\SoftDeck.Windows.exe"
Name: "{userdesktop}\SoftDeck Agent"; Filename: "{app}\SoftDeck.Windows.exe"; Tasks: desktop

[Run]
Filename: "{app}\SoftDeck.Windows.exe"; Description: "Launch SoftDeck Agent"; Flags: nowait postinstall skipifsilent
