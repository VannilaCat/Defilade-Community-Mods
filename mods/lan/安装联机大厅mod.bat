@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0mod-tools.ps1" install %*
exit /b %errorlevel%
