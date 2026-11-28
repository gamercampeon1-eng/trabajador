$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Data = Join-Path $Root "data\linux-vm"
$IsoName = "debian-13.8.0-amd64-netinst.iso"
$Iso = Join-Path $Data "debian-netinst.iso"
$Disk = Join-Path $Data "debian.qcow2"
$Base = "https://cdimage.debian.org/debian-cd/current/amd64/iso-cd"

function Find-Qemu([string]$Name) {
  $Candidates = @(
    (Join-Path $Root ("tools\qemu\" + $Name)),
    (Join-Path $Root ("tools\" + $Name)),
    (Join-Path $env:ProgramFiles ("qemu\" + $Name)),
    (Join-Path $env:ProgramFiles ("QEMU\" + $Name))
  )
  foreach ($Candidate in $Candidates) { if (Test-Path $Candidate) { return $Candidate } }
  $Command = Get-Command $Name -ErrorAction SilentlyContinue
  if ($Command) { return $Command.Source }
  return $null
}

New-Item -ItemType Directory -Force -Path $Data | Out-Null
$Qemu = Find-Qemu "qemu-system-x86_64.exe"
$QemuImg = Find-Qemu "qemu-img.exe"
if (-not $Qemu -or -not $QemuImg) {
  Write-Host ""
  Write-Host "No encuentro QEMU para Windows." -ForegroundColor Yellow
  Write-Host "Descarga QEMU x64 desde la página oficial del proyecto:"
  Write-Host "https://www.qemu.org/download/#windows"
  Write-Host "Copia la carpeta completa de QEMU a: $Root\tools\qemu"
  Write-Host "Deben estar qemu-system-x86_64.exe, qemu-img.exe y sus DLL."
  exit 2
}

if (-not (Test-Path $Iso)) {
  Write-Host "Descargando Debian 13.8 netinst desde el servidor oficial..."
  Invoke-WebRequest -Uri "$Base/$IsoName" -OutFile "$Iso.part"
  Move-Item "$Iso.part" $Iso -Force
}
Write-Host "Comprobando SHA-512 de la imagen..."
$Sums = Join-Path $Data "SHA512SUMS"
Invoke-WebRequest -Uri "$Base/SHA512SUMS" -OutFile $Sums
$Line = Get-Content $Sums | Where-Object { $_ -match "$IsoName$" } | Select-Object -First 1
if (-not $Line) { throw "No aparece la ISO en SHA512SUMS oficial." }
$Expected = (($Line.Trim() -split "\s+")[0]).ToLowerInvariant()
$Actual = (Get-FileHash -Path $Iso -Algorithm SHA512).Hash.ToLowerInvariant()
if ($Expected -ne $Actual) {
  Remove-Item $Iso -Force
  throw "La comprobación SHA-512 ha fallado. Se ha eliminado la descarga incompleta o alterada."
}

if (-not (Test-Path $Disk)) {
  Write-Host "Creando disco virtual dinámico de 32 GB (no ocupa 32 GB de entrada)..."
  & $QemuImg create -f qcow2 $Disk "32G"
  if ($LASTEXITCODE -ne 0) { throw "qemu-img no pudo crear el disco virtual." }
}

Write-Host ""
Write-Host "Preparación completada." -ForegroundColor Green
Write-Host "QEMU: $Qemu"
Write-Host "Disco: $Disk"
Write-Host "ISO: $Iso"
Write-Host "RAM inicial de la VM: 4 GB; CPU: 4 núcleos."
Write-Host ""
Write-Host "Ahora ejecuta INICIAR_TRABAJODOR.bat. En el instalador de Debian:"
Write-Host "1. Selecciona idioma y teclado."
Write-Host "2. Crea el usuario y contraseña de Linux."
Write-Host "3. En selección de software, marca solo 'Entorno de escritorio XFCE' y 'utilidades estándar del sistema'."
Write-Host "4. Instala GRUB en el disco virtual /dev/vda."
Write-Host "5. Al entrar al escritorio, vuelve a Trabajodor y pulsa 'Marcar instalación completada'."
