@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0mod-tools.ps1" uninstall %*
