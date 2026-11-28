@echo off
setlocal
cd /d "%~dp0"
echo ============================================
echo   TRABAJODOR - PREPARAR USB DESDE WINDOWS
echo ============================================
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0PREPARAR_USB_WINDOWS.ps1"
if errorlevel 1 (
  echo.
  echo No se pudo preparar la USB. Revisa el error anterior.
  pause
  exit /b 1
)
echo.
echo La memoria ya contiene los archivos principales.
echo En EducaAndOS ejecuta: bash PREPARAR_EDUCAANDOS.sh
pause
