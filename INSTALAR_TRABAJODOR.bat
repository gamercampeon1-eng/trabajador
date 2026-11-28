@echo off
setlocal
cd /d "%~dp0"

echo ============================================
echo   INSTALADOR PORTABLE DE TRABAJODOR
echo ============================================
echo.
echo Este instalador prepara una memoria USB para usar
echo Trabajodor en EducaAndOS. No instala Trabajodor
echo como una aplicacion nativa de Windows.
echo.
echo Requisitos:
echo   - USB exFAT o NTFS con al menos 12 GB libres
echo   - Internet durante la preparacion
echo   - Windows 10/11 con PowerShell y curl.exe
echo.
echo Las descargas se guardan en esta carpeta y se verifican.
echo No conectes una USB con datos importantes sin copia.
echo.
pause

if not exist "%~dp0PREPARAR_USB_WINDOWS.ps1" (
  echo ERROR: No encuentro PREPARAR_USB_WINDOWS.ps1.
  pause
  exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0PREPARAR_USB_WINDOWS.ps1"
if errorlevel 1 (
  echo.
  echo La preparacion fallo. Lee el mensaje anterior.
  pause
  exit /b 1
)

echo.
echo Preparacion terminada.
echo En EducaAndOS, abre esta carpeta y ejecuta:
echo   bash PREPARAR_EDUCAANDOS.sh
echo   bash INICIAR_EDUCAANDOS.sh
echo.
echo IMPORTANTE: aun falta validar el funcionamiento en el
echo equipo real del centro. Si EducaAndOS bloquea USB/noexec,
echo no intentes saltarte esa restriccion.
pause
