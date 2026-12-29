# Phone Desktop

Windows program that shows the phone's desktop on a laptop. The phone keeps its own screen; the laptop gets a second one with keyboard, mouse, sound and a shared clipboard, over the USB cable.

Needs Windows 11, the .NET SDK and WebView2 (part of Windows 11). To build and install it:

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```

It waits in the tray and starts with Windows. Connect the phone, press **Start** on the phone and allow the laptop once. `install.ps1 -Remove` takes it away again.
