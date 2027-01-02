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

call :find_script "sync-git.ps1" GIT_SCRIPT
if not defined GIT_SCRIPT (
    echo [ERROR] Cannot find sync-git.ps1 inside: %REPO_ROOT%
    pause >nul
    exit /b 4
)
call :find_script "sync-gdrive.ps1" GDRIVE_SCRIPT
if not defined GDRIVE_SCRIPT (
    echo [ERROR] Cannot find sync-gdrive.ps1 inside: %REPO_ROOT%
    pause >nul
    exit /b 4
)

echo === [1/2] GitHub (private commit/push + public snapshot) ===
powershell -NoProfile -ExecutionPolicy Bypass -File "%GIT_SCRIPT%" push
set "GIT_EXIT=%ERRORLEVEL%"
if not "%GIT_EXIT%"=="0" (
    echo.
    echo [FAILED] Git step failed with exit code %GIT_EXIT%. Google Drive sync skipped.
    pause >nul
    exit /b %GIT_EXIT%
)

echo.
echo === [2/2] Google Drive (sync push) ===
powershell -NoProfile -ExecutionPolicy Bypass -File "%GDRIVE_SCRIPT%" push
set "GDRIVE_EXIT=%ERRORLEVEL%"
echo.
if "%GDRIVE_EXIT%"=="0" (
    echo [DONE] Both GitHub and Google Drive synced. Press any key to close...
) else (
    echo [FAILED] Google Drive sync failed with exit code: %GDRIVE_EXIT%. Press any key to close...
)
pause >nul
exit /b %GDRIVE_EXIT%

:find_script
set "%~2="
if exist "%~dp0%~1" (
    set "%~2=%~dp0%~1"
    exit /b 0
)
if exist "%REPO_ROOT%\同步\%~1" (
    set "%~2=%REPO_ROOT%\同步\%~1"
    exit /b 0
)
for /f "usebackq delims=" %%F in (`powershell -NoProfile -Command "$f = Get-ChildItem -LiteralPath $env:REPO_ROOT -Filter '%~1' -Recurse -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '\\\.git(\\|$)' -and $_.FullName -notmatch '\\\.trash(\\|$)' } | Select-Object -First 1; if ($f) { $f.FullName }"`) do set "%~2=%%F"
exit /b 0