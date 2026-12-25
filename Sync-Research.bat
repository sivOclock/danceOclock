@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0" || exit /b 1
set "STATE=%LOCALAPPDATA%\danceOclock"
set "RCLONE_CONFIG=%STATE%\personal.conf"
set "RCLONE_DRIVE_ROOT_FOLDER_ID=root"
set "FILTER=--exclude /.sync-backups/** --exclude .git/** --drive-skip-shortcuts"
set "RC="
set "FOLDER="

rem Never put private files in a tracked directory.
if not exist ".git" goto unsafe
git check-ignore -q rNd/REPORT.md || goto unsafe
git ls-files --error-unmatch -- rNd >nul 2>&1
if not errorlevel 1 goto unsafe
if not exist "rNd\" mkdir "rNd" || goto fail
powershell.exe -NoProfile -Command "if ((Get-Item -LiteralPath .\rNd -Force -ErrorAction Stop).Attributes -band [IO.FileAttributes]::ReparsePoint) { exit 1 }" || goto unsafe

call :locate
if not defined RC (
 echo Installing rclone using Windows Package Manager...
 winget.exe install --id Rclone.Rclone --exact --source winget --scope user --accept-source-agreements --accept-package-agreements || goto install
 call :locate
)
if not defined RC goto install
if not exist "%STATE%\" mkdir "%STATE%" || goto fail
if not exist "%RCLONE_CONFIG%" goto login
if /i "%~1"=="login" goto login
goto verify

:login
echo Choose the personal Google account that owns My Drive/danceOclock/rNd.
echo Rclone requests Drive access. This script verifies the folder before copying.
"%RC%" config create research drive scope drive --no-output || goto fail

:verify
rem Remember the selected folder only in this Windows user's local profile.
set "PIN=%STATE%\research-folder.txt"
for /f "delims=" %%I in ('powershell.exe -NoProfile -Command "$rows = & $env:RC lsf research:danceOclock --dirs-only --format ip --drive-skip-shortcuts; if ($LASTEXITCODE) {exit 1}; $ids=@(foreach ($row in $rows) { if ($row -cmatch '^([A-Za-z0-9_-]+);rNd/$') {$Matches[1]} }); if ($ids.Count -eq 1) {Write-Output $ids[0]}"') do set "FOLDER=%%I"
if not defined FOLDER goto wrong
set "RCLONE_DRIVE_ROOT_FOLDER_ID=%FOLDER%"
if exist "%PIN%" (
 findstr /x /l /c:"%FOLDER%" "%PIN%" >nul || goto wrong
) else (
 "%RC%" lsf research: --files-only --include "/REPORT.md" --drive-skip-shortcuts | findstr /b /l /c:"REPORT.md" >nul || goto wrong
 echo Found My Drive/danceOclock/rNd with REPORT.md.
 echo Only continue if you signed into the correct personal account.
 choice /c YN /m "Trust this folder for two-way sync on this PC"
 if errorlevel 2 goto fail
 if errorlevel 1 (echo %FOLDER%)>"%PIN%"
 if not exist "%PIN%" goto fail
)
set "STAMP=%RANDOM%-%RANDOM%-%RANDOM%"
rem Copy both ways without propagating deletions. Keep replaced versions.
echo Downloading newer files...
"%RC%" copy research: "%CD%\rNd" --update %FILTER% --backup-dir "%STATE%\backups\%STAMP%" -P || goto fail
echo Uploading newer files...
"%RC%" copy "%CD%\rNd" research: --update %FILTER% --backup-dir "research:.sync-backups/%STAMP%" -P || goto fail
"%RC%" check "%CD%\rNd" research: %FILTER% || goto fail
echo Research sync verified.
if /i not "%~1"=="run" pause
exit /b 0

:locate
for /d %%D in ("%LOCALAPPDATA%\Microsoft\WinGet\Packages\Rclone.Rclone_*") do for /d %%V in ("%%D\rclone-v*-windows-*") do if exist "%%V\rclone.exe" set "RC=%%V\rclone.exe"
if not defined RC for %%R in (rclone.exe) do set "RC=%%~$PATH:R"
exit /b 0

:wrong
echo Cannot verify the folder. Check your account or run Sync-Research.bat login
goto fail
:unsafe
echo Stopped. Use a Git clone with an ignored, untracked, local rNd folder.
goto fail
:install
echo Install Microsoft App Installer for WinGet or install rclone from rclone.org and retry.
:fail
echo Sync incomplete. Check the messages above.
if /i not "%~1"=="run" pause
exit /b 1
