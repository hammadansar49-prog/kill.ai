@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\install.ps1"
if "%1"=="" pause
