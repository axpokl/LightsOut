@echo off
setlocal
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0all_results2_run.ps1" -Fresh
set "RESULT=%ERRORLEVEL%"
if not "%RESULT%"=="0" echo Benchmark failed. See the logs.
pause
endlocal & exit /b %RESULT%
