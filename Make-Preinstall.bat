@echo off
REM Double-click launcher - asks for Administrator, then runs the Win11 pre-installer.
powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process powershell -Verb RunAs -ArgumentList '-NoProfile -ExecutionPolicy Bypass -File ""%~dp0Preinstall-Win11.ps1""'"
