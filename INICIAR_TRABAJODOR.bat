@echo off
setlocal
cd /d "%~dp0"
where node >nul 2>nul
if errorlevel 1 (
  echo Falta Node.js 20 o superior. Descargalo de https://nodejs.org/
  echo Este lanzador no instala nada en Windows.
  pause
  exit /b 1
)
node -e "const v=process.versions.node.split('.').map(Number);if(v[0]<20)process.exit(1)" 
if errorlevel 1 (
  echo Necesitas Node.js 20 o superior.
  pause
  exit /b 1
)
if not exist "node_modules\ws\package.json" (
  echo Preparando dependencias locales de Trabajodor...
  call npm install --no-audit --no-fund
  if errorlevel 1 (
    echo No se pudieron instalar las dependencias. Comprueba Internet.
    pause
    exit /b 1
  )
)
if not exist "data\linux-vm\debian-netinst.iso" (
  echo No se encuentra la imagen de Linux. Ejecuta antes PREPARAR_LINUX.bat.
  pause
  exit /b 1
)
start "" "http://127.0.0.1:4179/"
call npm start
pause
