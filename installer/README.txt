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

  - Android must have started once since the last firmware flash or data wipe.
    If not, Wi-Fi, Bluetooth and mobile data will be missing in Debian.

How to install
  1. Unpack the whole zip.
  2. Switch the phone off. Hold Volume Down + Power until FASTBOOT shows.
  3. Plug it into the computer.
  4. Double-click install.bat and type ERASE when it asks.
  5. On the phone choose a name, username, PIN and time zone.

The installer writes only the partitions userdata and boot_a and makes slot a
active. At each start Debian marks slot a as working (partition misc), as
Android does. The bootloader, the modem's calibration and the partition table
are never written.

Works: display, touch, rotation, speaker, charging, brightness, Wi-Fi,
Bluetooth, mobile data. Does not work: phone calls, INCLUDING EMERGENCY CALLS,
and the fingerprint reader.

SSH is off until you switch it on:  sudo systemctl enable --now ssh
Then sign in from a computer:       ssh yourname@the-phone's-address

Source: https://github.com/jay3042005/GustLinux
