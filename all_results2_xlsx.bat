@echo off
setlocal
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0all_results2_xlsx.ps1"
set "RESULT=%ERRORLEVEL%"
if not "%RESULT%"=="0" echo Failed. See the error above.
pause
endlocal & exit /b %RESULT%
