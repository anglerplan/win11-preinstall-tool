@echo off
REM Double-click to open the Win11 Pre-install app (simple window, a few choices).
powershell -NoProfile -ExecutionPolicy Bypass -STA -Command "Start-Process powershell -Verb RunAs -ArgumentList '-NoProfile -ExecutionPolicy Bypass -STA -File ""%~dp0Win11Preinstall-App.ps1""'"
