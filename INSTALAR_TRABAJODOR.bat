@echo off
setlocal
title Instalador automatico de Trabajodor
echo ============================================
echo      TRABAJODOR - INSTALADOR AUTOMATICO
echo ============================================
echo.
echo Solo tienes que elegir la memoria USB.
echo El instalador descargara el proyecto y sus componentes.
echo No formatea la USB ni borra tus otros archivos.
echo.
where curl.exe >nul 2>nul
if errorlevel 1 (
  echo ERROR: Windows no encuentra curl.exe.
  echo Necesitas Windows 10 u 11 actualizado y conexion a Internet.
  pause
  exit /b 1
)
set "SETUP=%TEMP%\INSTALADOR_AUTOMATICO_USB.ps1"
echo Descargando el instalador...
curl.exe --fail --location --retry 3 --silent --show-error "https://raw.githubusercontent.com/gamercampeon1-eng/trabajador/main/INSTALADOR_AUTOMATICO_USB.ps1" --output "%SETUP%"
if errorlevel 1 (
  echo.
  echo No se pudo descargar el instalador. Comprueba Internet.
  pause
  exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SETUP%"
if errorlevel 1 (
  echo.
  echo La instalacion no se ha completado. Lee el error anterior.
  pause
  exit /b 1
)
endlocal
