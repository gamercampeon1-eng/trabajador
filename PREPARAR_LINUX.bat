@echo off
setlocal
cd /d "%~dp0"
echo ============================================
echo   TRABAJODOR - PREPARACION PORTABLE
echo ============================================
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Prepare-Portable-Node.ps1"
if errorlevel 1 (
  echo.
  echo No se pudo preparar Node.js portable.
  pause
  exit /b 1
)
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Prepare-Linux.ps1"
if errorlevel 1 (
  echo.
  echo Node portable esta preparado, pero Linux aun necesita revision.
  pause
  exit /b 1
)
echo.
pause
