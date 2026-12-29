GustLinux for the POCO C65 (gust)
Debian 13 with the iOS 27 style interface. Test version.

THIS ERASES EVERYTHING ON THE PHONE. IT REPLACES ANDROID.

What you need
  - A POCO C65 "gust" with an unlocked bootloader, slot a active.
    Built and used on one phone only (c3upg, HyperOS OS1.0.5.0.UGPMIXM firmware).
    Another firmware or another version of the hardware may not start, and may
    need the original firmware to be restored.
  - The original firmware for your phone and region, so that you can go back.
  - Windows 10 or 11, a USB cable, and 2.6 GB of free space for this folder.

How to install
  1. Unpack the whole zip.
  2. Switch the phone off. Hold Volume Down + Power until FASTBOOT shows.
  3. Plug it into the computer.
  4. Double-click install.bat and type ERASE when it asks.
  5. On the phone choose a name, username, PIN and time zone.

It writes only the partitions userdata and boot_a. It never touches the
bootloader, the modem's calibration or the partition table.

Works: display, touch, speaker, charging, brightness. Known problem: Wi-Fi,
Bluetooth and mobile data can fail after a fresh install. The screen does not
rotate yet. Does not work: phone calls, INCLUDING EMERGENCY CALLS,
and the fingerprint reader.

SSH is off until you switch it on:  sudo systemctl enable --now ssh
Then sign in from a computer:       ssh yourname@the-phone's-address

Source: https://github.com/jay3042005/GustLinux
