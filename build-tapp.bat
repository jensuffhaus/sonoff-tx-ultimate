@echo off
REM TX Ultimate TAPP Builder - CMD Wrapper
REM Simply calls the PowerShell script

powershell.exe -ExecutionPolicy Bypass -File "%~dp0build-tapp.ps1"

