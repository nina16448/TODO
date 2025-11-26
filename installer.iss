[Setup]
AppId={{5B566538-42B1-4826-A479-AF079F24A65D}}
AppName=ToDoToDo
AppVersion=1.2.3
AppPublisher=Huiiii
DefaultDirName={autopf}\ToDoToDo
DefaultGroupName=ToDoToDo
UninstallDisplayIcon={app}\totodo.exe
OutputDir=installer
OutputBaseFilename=totodo_setup
SetupIconFile=assets\images\logo.ico
Compression=lzma
SolidCompression=yes
ArchitecturesInstallIn64BitMode=x64

[Languages]
Name: "default"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "建立桌面捷徑"; GroupDescription: "其他選項:"; Flags: checkedonce

[Files]
Source: "build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion createallsubdirs
Source: "assets\fonts\*"; DestDir: "{app}\assets\fonts"; Flags: ignoreversion recursesubdirs
Source: "assets\images\*"; DestDir: "{app}\assets\images"; Flags: ignoreversion recursesubdirs
Source: "watchdog.exe"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\ToDoToDo"; Filename: "{app}\totodo.exe"
Name: "{commondesktop}\ToDoToDo"; Filename: "{app}\totodo.exe"; Tasks: desktopicon; IconFilename: "{app}\assets\images\logo.ico"

[Run]
Filename: "{app}\totodo.exe"; Description: "啟動 ToDoToDo"; Flags: nowait postinstall skipifsilent
Filename: "cmd.exe"; Parameters: "/C schtasks /Create /SC ONLOGON /TN ""ToDoAutoRun"" /TR """"{app}\totodo.exe"""" /RL HIGHEST /F"; Flags: runhidden
Filename: "cmd.exe"; Parameters: "/C schtasks /Create /SC MINUTE /MO 1 /TN ""ToDoWatchdog"" /TR """"{app}\watchdog.exe"""" /RL HIGHEST /F"; Flags: runhidden

[UninstallRun]
Filename: "schtasks"; Parameters: "/Delete /TN ""ToDoAutoRun"" /F"; Flags: runhidden
Filename: "schtasks"; Parameters: "/Delete /TN ""ToDoWatchdog"" /F"; Flags: runhidden
