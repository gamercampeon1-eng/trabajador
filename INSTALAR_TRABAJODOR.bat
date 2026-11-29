@echo off
setlocal EnableExtensions
title Trabajodor - Instalador automatico

echo ============================================
echo       TRABAJODOR - INSTALADOR USB
echo ============================================
echo.
echo Este archivo prepara la memoria USB automaticamente.
echo Descargara el proyecto y todos sus componentes.
echo No formatea la USB ni borra tus otros archivos.
echo.
echo Necesitas Windows 10/11 y conexion a Internet.
echo.

where curl.exe >nul 2>nul
if errorlevel 1 (
  echo ERROR: No se encuentra curl.exe.
  echo Actualiza Windows 10/11 o utiliza un equipo con curl.exe.
  pause
  exit /b 1
)

set "SETUP=%TEMP%\Trabajodor-Instalador-%RANDOM%-%RANDOM%.ps1"
echo Descargando el instalador...
curl.exe --fail --location --retry 4 --retry-delay 2 --silent --show-error "https://raw.githubusercontent.com/gamercampeon1-eng/trabajador/main/INSTALADOR_AUTOMATICO_USB.ps1" --output "%SETUP%"
if errorlevel 1 (
  echo.
  echo ERROR: No se pudo descargar el instalador.
  echo Comprueba la conexion a Internet e intentalo de nuevo.
  del "%SETUP%" >nul 2>nul
  pause
  exit /b 1
)
if not exist "%SETUP%" (
  echo ERROR: El instalador descargado no aparece.
  pause
  exit /b 1
)

echo.
echo Abriendo el asistente para elegir la memoria USB...
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%SETUP%"
set "RESULT=%ERRORLEVEL%"
del "%SETUP%" >nul 2>nul

if not "%RESULT%"=="0" (
  echo.
  echo La preparacion no ha terminado correctamente.
  echo Lee el error mostrado arriba y vuelve a intentarlo.
  pause
  exit /b %RESULT%
)

echo.
echo Proceso finalizado.
endlocal
