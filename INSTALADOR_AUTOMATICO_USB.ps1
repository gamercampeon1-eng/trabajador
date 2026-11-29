#requires -Version 5.1
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Show-ErrorAndExit([string]$Message) {
  Write-Host ''
  Write-Host $Message -ForegroundColor Red
  Read-Host 'Pulsa ENTER para cerrar'
  exit 1
}

try {
  Add-Type -AssemblyName System.Windows.Forms
  Add-Type -AssemblyName System.Drawing
  Write-Host ''
  Write-Host 'TRABAJODOR - INSTALADOR AUTOMATICO PARA USB' -ForegroundColor Cyan
  Write-Host 'Este instalador descarga el proyecto y prepara todos sus componentes.'
  Write-Host 'No instala Ollama ni requiere permisos de administrador.'
  Write-Host ''
  Write-Host 'Necesitas Windows 10/11, Internet y una USB exFAT/NTFS con 12 GB libres.'
  Write-Host 'No se borrara la memoria: se creara una carpeta llamada Trabajodor.'
  Write-Host ''

  $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
  $dialog.Description = 'Selecciona la RAIZ de tu memoria USB (por ejemplo E:\).'
  $dialog.ShowNewFolderButton = $false
  if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
    Show-ErrorAndExit 'Operacion cancelada. No se ha modificado ninguna unidad.'
  }
  $selected = (Resolve-Path -LiteralPath $dialog.SelectedPath).Path
  $root = [System.IO.Path]::GetPathRoot($selected)
  $drive = New-Object System.IO.DriveInfo($root)
  if ($drive.DriveFormat -notin @('exFAT','NTFS')) {
    Show-ErrorAndExit "La unidad debe estar en exFAT o NTFS. Formato detectado: $($drive.DriveFormat)."
  }
  if ($drive.AvailableFreeSpace -lt 12GB) {
    Show-ErrorAndExit ('La unidad necesita 12 GB libres. Disponibles: {0:N1} GB.' -f ($drive.AvailableFreeSpace / 1GB))
  }
  $target = Join-Path $root 'Trabajodor'
  if (Test-Path -LiteralPath $target) {
    Show-ErrorAndExit "Ya existe $target. Renombra esa carpeta o elige otra unidad para evitar sobrescribir tus archivos."
  }

  $confirm = [System.Windows.Forms.MessageBox]::Show(
    "Se preparara la unidad $root en la carpeta Trabajodor. No se formateara ni se borrara el resto de la USB. Continuar?",
    'Confirmar preparacion',
    [System.Windows.Forms.MessageBoxButtons]::YesNo,
    [System.Windows.Forms.MessageBoxIcon]::Warning
  )
  if ($confirm -ne [System.Windows.Forms.DialogResult]::Yes) {
    Show-ErrorAndExit 'Operacion cancelada.'
  }

  $work = Join-Path $env:TEMP ('Trabajodor-Setup-' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $work -Force | Out-Null
  $zip = Join-Path $work 'trabajodor.zip'
  $extract = Join-Path $work 'extract'
  Write-Host ''
  Write-Host '[1/2] Descargando los archivos de Trabajodor...' -ForegroundColor Cyan
  $url = 'https://github.com/gamercampeon1-eng/trabajador/archive/refs/heads/main.zip'
  & curl.exe --fail --location --retry 4 --retry-delay 2 --silent --show-error --output $zip $url
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path $zip)) {
    throw 'No se pudo descargar el proyecto desde GitHub. Comprueba Internet e inténtalo de nuevo.'
  }
  Expand-Archive -LiteralPath $zip -DestinationPath $extract -Force
  $source = Get-ChildItem -LiteralPath $extract -Directory | Select-Object -First 1
  if (-not $source -or -not (Test-Path (Join-Path $source.FullName 'PREPARAR_USB_WINDOWS.ps1'))) {
    throw 'El ZIP descargado no contiene la estructura esperada del proyecto.'
  }

  Write-Host '[2/2] Copiando el proyecto a la memoria USB...' -ForegroundColor Cyan
  New-Item -ItemType Directory -Path $target -Force | Out-Null
  Copy-Item -Path (Join-Path $source.FullName '*') -Destination $target -Recurse -Force
  $preparer = Join-Path $target 'PREPARAR_USB_WINDOWS.ps1'
  if (-not (Test-Path $preparer)) { throw 'No se encontro el preparador de USB.' }

  Write-Host ''
  Write-Host 'Ahora se descargaran y verificaran el modelo de IA, Debian, QEMU y las dependencias.' -ForegroundColor Green
  Write-Host 'Esta parte puede tardar bastante y necesita Internet.'
  Write-Host ''
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $preparer
  if ($LASTEXITCODE -ne 0) { throw 'La descarga o preparacion de los componentes no termino correctamente.' }

  Write-Host ''
  Write-Host 'TRABAJODOR SE HA PREPARADO EN LA USB.' -ForegroundColor Green
  Write-Host "Carpeta: $target"
  Write-Host 'En EducaAndOS, abre una terminal en esa carpeta y ejecuta:'
  Write-Host 'bash PREPARAR_EDUCAANDOS.sh'
  Write-Host 'bash INICIAR_EDUCAANDOS.sh'
  Write-Host ''
  Write-Host 'La compatibilidad final debe comprobarse en el equipo del centro.'
  Read-Host 'Pulsa ENTER para cerrar'
}
catch {
  Write-Host ''
  Write-Host ('ERROR: ' + $_.Exception.Message) -ForegroundColor Red
  Read-Host 'Pulsa ENTER para cerrar'
  exit 1
}
finally {
  if ($work -and (Test-Path -LiteralPath $work)) {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
  }
}
