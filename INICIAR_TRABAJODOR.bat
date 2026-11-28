@echo off
setlocal
cd /d "%~dp0"
set "NODE_DIR=%~dp0tools\node"
set "NODE_EXE="
set "NPM_CMD="

if exist "%NODE_DIR%\node.exe" (
  set "NODE_EXE=%NODE_DIR%\node.exe"
  set "NPM_CMD=%NODE_DIR%\npm.cmd"
  set "PATH=%NODE_DIR%;%PATH%"
) else (
  for %%N in (node.exe) do set "NODE_EXE=%%~$PATH:N"
  for %%N in (npm.cmd) do set "NPM_CMD=%%~$PATH:N"
)

if not defined NODE_EXE (
  echo Falta Node.js. Ejecuta primero PREPARAR_LINUX.bat para preparar el runtime portable.
  pause
  exit /b 1
)
if not defined NPM_CMD (
  echo Falta npm.cmd. Vuelve a ejecutar PREPARAR_LINUX.bat.
  pause
  exit /b 1
)

"%NODE_EXE%" -e "const v=process.versions.node.split('.').map(Number);if(v[0]<20)process.exit(1)"
if errorlevel 1 (
  echo Necesitas Node.js 20 o superior.
  pause
  exit /b 1
)
if not exist "node_modules\ws\package.json" (
  echo Preparando dependencias locales de Trabajodor...
  call "%NPM_CMD%" install --no-audit --no-fund --no-progress
  if errorlevel 1 (
    echo No se pudieron instalar las dependencias. Comprueba Internet.
    pause
    exit /b 1
  )
)
start "" "http://127.0.0.1:4179/"
"%NODE_EXE%" src\local-runtime\server.js
if errorlevel 1 (
  echo.
  echo Trabajodor se ha cerrado con un error. Revisa el mensaje anterior.
  pause
)
