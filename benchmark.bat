@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\benchmark.ps1"
if "%1"=="" pause
