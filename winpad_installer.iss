; Open this file in Inno Setup (https://jrsoftware.org/isinfo.php) and press Build -> Compile
; after running build_exe.bat. Output: Output\WinPadRemoteSetup.exe

[Setup]
AppName=WinPad Remote Server
AppVersion=1.0.0
DefaultDirName={autopf}\WinPad Remote
DefaultGroupName=WinPad Remote
OutputBaseFilename=WinPadRemoteSetup
Compression=lzma2
SolidCompression=yes
PrivilegesRequired=admin
WizardStyle=modern

[Files]
Source: "dist\WinPadServer.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "dist\WinPadDisplayStream.exe"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\WinPad Remote Server (Pair QR)"; Filename: "{app}\WinPadServer.exe"
Name: "{group}\Uninstall WinPad Remote"; Filename: "{uninstallexe}"
Name: "{userstartup}\WinPad Remote (Background)"; Filename: "{app}\WinPadServer.exe"; Parameters: "--quiet"; Tasks: autostart

[Tasks]
Name: "autostart"; Description: "Start WinPad Remote silently when I sign in to Windows"; Flags: checkedonce
Name: "firewall"; Description: "Allow local Wi-Fi ports (Private network only) in Windows Firewall"; Flags: checkedonce

[Run]
Filename: "netsh"; Parameters: "advfirewall firewall add rule name=""WinPad Remote (WebSocket)"" dir=in action=allow protocol=TCP localport=8765 profile=private"; Flags: runhidden; Tasks: firewall
Filename: "netsh"; Parameters: "advfirewall firewall add rule name=""WinPad Remote (UDP Cursor)"" dir=in action=allow protocol=UDP localport=8766 profile=private"; Flags: runhidden; Tasks: firewall
Filename: "netsh"; Parameters: "advfirewall firewall add rule name=""WinPad Remote (mDNS)"" dir=in action=allow protocol=UDP localport=5353 profile=private"; Flags: runhidden; Tasks: firewall
Filename: "netsh"; Parameters: "advfirewall firewall add rule name=""WinPad Remote (2nd Monitor)"" dir=in action=allow protocol=TCP localport=8767 profile=private"; Flags: runhidden; Tasks: firewall
Filename: "{app}\WinPadServer.exe"; Description: "Launch WinPad Remote now to show pairing QR code"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "netsh"; Parameters: "advfirewall firewall delete rule name=""WinPad Remote (WebSocket)"""; Flags: runhidden
Filename: "netsh"; Parameters: "advfirewall firewall delete rule name=""WinPad Remote (UDP Cursor)"""; Flags: runhidden
Filename: "netsh"; Parameters: "advfirewall firewall delete rule name=""WinPad Remote (mDNS)"""; Flags: runhidden
Filename: "netsh"; Parameters: "advfirewall firewall delete rule name=""WinPad Remote (2nd Monitor)"""; Flags: runhidden
