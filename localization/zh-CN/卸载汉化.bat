@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0zh-tools.ps1" uninstall %*
