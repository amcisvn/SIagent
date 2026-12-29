@echo off
setlocal
REM SIagent - Universal Windows Entrypoint for Apostate Windows Agent
REM Usage:
REM   deploy.cmd                 (install/start + watchdog + verify)
REM   deploy.cmd -Update         (force re-download latest Windows bundle)
REM   deploy.cmd -Verify         (verify running agent health/AAIO/JPEG/input)
REM   deploy.cmd -Stop           (stop watchdog + apostate.exe + browser)
REM   deploy.cmd -Foreground     (run in foreground)
REM   deploy.cmd -InstallTask    (register Windows Scheduled Task on logon)

set "SCRIPT_DIR=%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%deploy.ps1" %*
exit /b %ERRORLEVEL%
