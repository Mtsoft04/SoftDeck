# Windows Setup EXE packaging

After `Scripts/build-windows.sh x64 Release` or its ARM64 counterpart, compile `Scripts/package-windows.ps1 -Architecture x64 -Version 1.0.0 -Compiler <ISCC.exe>` on Windows. The installer targets Windows 11 build 22000 or later and checks the payload's native host architecture. That is an installer policy. Runtime support on every Windows build needs native testing.

The setup uses a stable per-user AppId and installs into LocalAppData Programs. Normal uninstall leaves the per-user workspace, resources and trust database. An installer can be signed through Windows certificate-store thumbprint and HTTPS timestamp options. Unsigned packages remain subject to normal SmartScreen policy. [Inno Setup architecture identifiers](https://jrsoftware.org/inno-setup/documentation/topic_archidentifiers.htm).
