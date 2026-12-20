@echo off
rem Builds the emote wheel out of your own Fortnite and GTA VI and installs it. Close GTA VI and Fortnite first.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\build.ps1" %*
pause
