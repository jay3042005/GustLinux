# Phone Desktop

Windows program that shows the phone's desktop on a laptop. The phone keeps its own screen; the laptop gets a second one with keyboard, mouse, sound and a shared clipboard, over the USB cable.

**[Download PhoneDesktop.exe](https://github.com/jay3042005/GustLinux/releases/download/debian-13-test2/PhoneDesktop.exe)** and start it; there is nothing to install. It needs 64-bit Windows with WebView2 (part of Windows 11). It is not signed, so Windows may warn at the first start.

It waits in the tray; **Start with Windows** is in its menu. Connect the phone, press **Start** on the phone and allow the laptop once. Program and phone have to be of the same release.

## Build it yourself

With the .NET 11 SDK. This also installs it and starts it with Windows:

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```

`install.ps1 -Remove` takes it away again. The single file of the release:

```powershell
dotnet publish -c Release -r win-x64 --self-contained -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -p:EnableCompressionInSingleFile=true
```
