@echo off
rem GustLinux installer for the POCO C65 (gust). Erases Android and everything on the phone.
rem Writes two partitions only, userdata and boot_a, and makes slot a active.
rem Test without a phone:  set FASTBOOT=path\to\another\fastboot  before starting this.
setlocal EnableExtensions DisableDelayedExpansion
title GustLinux installer
cd /d "%~dp0"
set "LOG=%~dp0install-log.txt"
> "%LOG%" echo GustLinux installer %DATE% %TIME%
echo.
echo   GustLinux for the POCO C65
echo   Debian 13 with the iOS 27 style interface
echo.

rem ---- the files
if not exist boot.img goto unpacked
if not exist SHA256SUMS goto unpacked
if not exist debian\part000.simg goto unpacked

rem ---- fastboot: given, beside this file, installed, or downloaded from Google
if defined FASTBOOT goto have
if exist "%~dp0platform-tools\fastboot.exe" set "FASTBOOT=%~dp0platform-tools\fastboot.exe" & goto have
for %%f in (fastboot.exe) do if not "%%~$PATH:f"=="" set "FASTBOOT=%%~$PATH:f"
if defined FASTBOOT goto have
echo   Downloading fastboot from Google...
curl.exe -fsSL -o platform-tools.zip https://dl.google.com/android/repository/platform-tools-latest-windows.zip || goto nofastboot
tar.exe -xf platform-tools.zip || goto nofastboot
del platform-tools.zip
set "FASTBOOT=%~dp0platform-tools\fastboot.exe"
if not exist "%FASTBOOT%" goto nofastboot
:have

echo   [1/4] Checking the files. This takes a moment.
set /a FILES=0
for /f "usebackq tokens=1,2" %%a in ("SHA256SUMS") do call :hash %%a "%%b" || goto broken
if %FILES% LSS 3 goto broken

rem ---- the phone
echo   [2/4] Looking for the phone
set "FOUND="
set /a COUNT=0
for /f "tokens=1,2" %%a in ('call "%FASTBOOT%" devices 2^>nul') do if /i "%%b"=="fastboot" set "FOUND=%%a" & set /a COUNT+=1
if %COUNT%==0 goto nophone
if not %COUNT%==1 goto many
call :ask product
if /i not "%GOT%"=="gust" set "WHY=This phone is '%GOT%', not a POCO C65 'gust'." & goto wrong
call :ask is-userspace
if /i "%GOT%"=="yes" set "WHY=The phone is in fastbootd. Restart it into the normal fastboot screen." & goto wrong
call :ask unlocked
if /i not "%GOT%"=="yes" set "WHY=The bootloader is locked. Unlock it first." & goto wrong
call :ask current-slot
if /i not "%GOT%"=="a" set "WHY=Slot '%GOT%' is active. Only slot a is supported." & goto slot
call :ask partition-size:boot_a
if /i not "%GOT%"=="4000000" set "WHY=The boot partition has an unexpected size, %GOT%." & goto wrong

echo.
echo   This ERASES EVERYTHING on the phone: Android, apps, photos and files.
echo   Keep the battery above 50 %% and do not touch the cable.
echo   It can fail. Go on only if you know how to restore this phone's own firmware.
echo.
set "SURE="
set /p "SURE=  Type ERASE to go on: "
if not "%SURE%"=="ERASE" echo   Nothing was changed.& goto stop

rem ---- writing
echo   [3/4] Installing Debian
call :run erase userdata || goto failed
for /f %%n in ('dir /b debian\part*.simg ^| find /c /v ""') do set "PARTS=%%n"
set /a N=0
for /f %%p in ('dir /b /on debian\part*.simg') do call :part %%p || goto failed
echo   [4/4] Installing the boot image
call :run flash boot_a boot.img || goto failed
rem A fresh count of start tries. The system marks the slot as good when it runs.
call :run set_active a || goto failed

echo.
echo   Done. The phone starts now. The first start can take a few minutes;
echo   then choose your name, username and PIN on its screen.
call :run reboot
goto end

:hash
set "SUM="
for /f "skip=1 delims=" %%h in ('certutil -hashfile "%~2" SHA256 2^>nul') do if not defined SUM set "SUM=%%h"
if not defined SUM echo   Missing: %~2& exit /b 1
set "SUM=%SUM: =%"
if /i not "%SUM%"=="%~1" echo   Damaged: %~2& exit /b 1
set /a FILES+=1
exit /b 0

:ask
set "GOT="
for /f "tokens=1,2" %%a in ('call "%FASTBOOT%" -s %FOUND% getvar %1 2^>^&1') do if /i "%%a"=="%1:" set "GOT=%%b"
>> "%LOG%" echo %1: %GOT%
exit /b 0

:part
set /a N+=1
echo         %N% of %PARTS%
call :run -S 0 flash userdata debian\%1
exit /b %ERRORLEVEL%

:run
>> "%LOG%" echo ^> fastboot %*
call "%FASTBOOT%" -s %FOUND% %* >> "%LOG%" 2>&1
exit /b %ERRORLEVEL%

:unpacked
echo   Files are missing. Unpack the whole zip first, then start install.bat from the folder.
goto stop
:broken
echo   The download is damaged. Download the zip again. Nothing was changed.
goto stop
:nofastboot
echo   Could not get fastboot. Download "SDK Platform-Tools for Windows" from
echo   https://developer.android.com/tools/releases/platform-tools
echo   and unpack its platform-tools folder beside install.bat.
goto stop
:nophone
echo   No phone in fastboot mode. Switch it off, hold Volume Down + Power until FASTBOOT
echo   shows, plug it in and start this again. If it does show FASTBOOT, the USB driver is missing.
goto stop
:many
echo   More than one phone is connected. Leave only the POCO C65.
goto stop
:wrong
echo   STOPPED: %WHY%
echo   Nothing was changed.
goto stop
:slot
echo   STOPPED: %WHY%
echo   Nothing was changed. If GustLinux was on this phone and stopped starting, run
echo   these two commands and then start install.bat again:
echo     "%FASTBOOT%" set_active a
echo     "%FASTBOOT%" reboot bootloader
goto stop
:failed
echo.
echo   FAILED. Do not restart the phone. Leave it in fastboot, check the cable and
echo   start install.bat again. What fastboot said is in install-log.txt.
:stop
echo.
if not defined NOPAUSE pause
exit /b 1
:end
echo.
if not defined NOPAUSE pause
exit /b 0
