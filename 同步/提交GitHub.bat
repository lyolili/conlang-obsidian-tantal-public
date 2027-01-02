@echo off
chcp 65001 >nul
setlocal EnableExtensions

set "REPO_ROOT="
set "CUR=%~dp0"
:find_root
if "%CUR:~-1%"=="\" set "CUR=%CUR:~0,-1%"
if exist "%CUR%\.git" (
    set "REPO_ROOT=%CUR%"
    goto root_found
)
for %%I in ("%CUR%\..") do set "PARENT=%%~fI"
if /i "%PARENT%"=="%CUR%" goto root_missing
set "CUR=%PARENT%"
goto find_root

:root_missing
echo [ERROR] Cannot locate repository root (.git) from: %~dp0
pause >nul
exit /b 3

:root_found
cd /d "%REPO_ROOT%"

set "TARGET_SCRIPT="
if exist "%~dp0sync-git.ps1" set "TARGET_SCRIPT=%~dp0sync-git.ps1"
if not defined TARGET_SCRIPT if exist "%REPO_ROOT%\同步\sync-git.ps1" set "TARGET_SCRIPT=%REPO_ROOT%\同步\sync-git.ps1"
if not defined TARGET_SCRIPT (
    for /f "usebackq delims=" %%F in (`powershell -NoProfile -Command "$f = Get-ChildItem -LiteralPath $env:REPO_ROOT -Filter 'sync-git.ps1' -Recurse -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '\\\.git(\\|$)' -and $_.FullName -notmatch '\\\.trash(\\|$)' } | Select-Object -First 1; if ($f) { $f.FullName }"`) do set "TARGET_SCRIPT=%%F"
)
if not defined TARGET_SCRIPT (
    echo [ERROR] Cannot find sync-git.ps1 inside: %REPO_ROOT%
    pause >nul
    exit /b 4
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%TARGET_SCRIPT%" push
set "EXIT_CODE=%ERRORLEVEL%"
echo.
if "%EXIT_CODE%"=="0" (
    echo [DONE] GitHub private repo ^& public snapshot finished. Press any key to close...
) else (
    echo [FAILED] Exit code: %EXIT_CODE%. Press any key to close...
)
pause >nul
exit /b %EXIT_CODE%
