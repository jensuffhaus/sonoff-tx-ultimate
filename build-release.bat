@echo off
REM TX Ultimate Release Builder - CMD Wrapper
REM Passes any arguments (e.g. -Version v1.0.0 -Force) to the PowerShell script
powershell.exe -ExecutionPolicy Bypass -File "%~dp0build-release.ps1" %*
