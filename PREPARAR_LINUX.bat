@echo off
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Prepare-Linux.ps1"
if errorlevel 1 (
  echo.
  echo No se pudo preparar Linux. Revisa el mensaje anterior.
  pause
  exit /b 1
)
echo.
pause
