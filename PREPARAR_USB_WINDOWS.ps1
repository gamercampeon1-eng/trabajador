$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Root = (Resolve-Path $PSScriptRoot).Path
$Tools = Join-Path $Root "tools"
$Cache = Join-Path $Tools "cache"
$Models = Join-Path $Root "data\models"
$VmData = Join-Path $Root "data\linux-vm"
$Temp = Join-Path ([System.IO.Path]::GetTempPath()) ("trabajodor-win-" + [guid]::NewGuid().ToString("N"))

function Fail([string]$Message) {
  throw $Message
}

function Save-Text([string]$Path, [string]$Value) {
  $Encoding = [System.Text.UTF8Encoding]::new($false)
  [System.IO.File]::WriteAllText($Path, $Value, $Encoding)
}

function Download-Verified([string]$Url, [string]$Destination, [string]$Algorithm, [string]$Expected) {
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Destination) | Out-Null
  if (Test-Path -LiteralPath $Destination) {
    $Existing = (Get-FileHash -LiteralPath $Destination -Algorithm $Algorithm).Hash.ToLowerInvariant()
    if ($Existing -eq $Expected.ToLowerInvariant()) {
      Write-Host "Ya verificado: $(Split-Path -Leaf $Destination)" -ForegroundColor Green
      return
    }
  }
  $Part = "$Destination.part"
  Remove-Item $Part -Force -ErrorAction SilentlyContinue
  Write-Host "Descargando $(Split-Path -Leaf $Destination)..."
  & curl.exe --fail --location --retry 5 --retry-delay 2 --silent --show-error --output $Part $Url
  if ($LASTEXITCODE -ne 0) { Fail "Falló la descarga: $Url" }
  $Actual = (Get-FileHash -LiteralPath $Part -Algorithm $Algorithm).Hash.ToLowerInvariant()
  if ($Actual -ne $Expected.ToLowerInvariant()) {
    Remove-Item $Part -Force -ErrorAction SilentlyContinue
    Fail "La verificación $Algorithm ha fallado para $(Split-Path -Leaf $Destination)."
  }
  Move-Item -LiteralPath $Part -Destination $Destination -Force
}

try {
  New-Item -ItemType Directory -Force -Path $Tools,$Cache,$Models,$VmData | Out-Null
  $DriveRoot = [System.IO.Path]::GetPathRoot($Root)
  $Drive = [System.IO.DriveInfo]::new($DriveRoot)
  if ($Drive.DriveFormat -notin @("exFAT","NTFS")) {
    Fail "La USB debe estar en exFAT o NTFS. El formato actual es $($Drive.DriveFormat). FAT32 no admite los archivos grandes de Linux."
  }
  $FreeGB = [math]::Floor($Drive.AvailableFreeSpace / 1GB)
  if ($FreeGB -lt 12) { Fail "Necesitas al menos 12 GB libres en la memoria USB; quedan $FreeGB GB." }
  if (-not (Get-Command curl.exe -ErrorAction SilentlyContinue)) { Fail "No encuentro curl.exe. Usa Windows 10/11 actualizado." }

  Write-Host ""
  Write-Host "TRABAJODOR — PREPARACIÓN DE USB DESDE WINDOWS" -ForegroundColor Cyan
  Write-Host "Unidad: $DriveRoot · Formato: $($Drive.DriveFormat) · Libres: $FreeGB GB"
  Write-Host "Los binarios descargados son para EducaAndOS Linux x86_64; Windows solo prepara la memoria."

  # Node.js Windows temporal: npm instala únicamente los paquetes JavaScript de noVNC y ws en la USB.
  Write-Host ""
  Write-Host "[1/5] Preparando dependencias web..."
  $Index = Invoke-RestMethod -Uri "https://nodejs.org/dist/index.json" -Headers @{ "User-Agent"="Trabajodor-USB" }
  $Release = $Index | Where-Object { $_.version -match "^v24\." -and $_.lts } | Select-Object -First 1
  if (-not $Release) { Fail "No se encontró Node.js 24 LTS." }
  $Version = $Release.version
  $NodeWin = "node-$Version-win-x64.zip"
  $NodeLinux = "node-$Version-linux-x64.tar.xz"
  $NodeBase = "https://nodejs.org/dist/$Version"

  $Sums = Invoke-WebRequest -Uri "$NodeBase/SHASUMS256.txt" -Headers @{ "User-Agent"="Trabajodor-USB" }
  if (-not $WinLine -or -not $LinuxLine) { Fail "No se encontraron las sumas oficiales de Node.js." }
  $WinHash = (($WinLine.Trim() -split "\s+")[0]).ToLowerInvariant()
  $LinuxHash = (($LinuxLine.Trim() -split "\s+")[0]).ToLowerInvariant()

  $NodeZip = Join-Path $Temp $NodeWin
  New-Item -ItemType Directory -Force -Path $Temp | Out-Null
  Download-Verified "$NodeBase/$NodeWin" $NodeZip "SHA256" $WinHash
  $ExtractWin = Join-Path $Temp "node-win"
  Expand-Archive -LiteralPath $NodeZip -DestinationPath $ExtractWin -Force
  $NodeFolder = Join-Path $ExtractWin "node-$Version-win-x64"
  $NodeExe = Join-Path $NodeFolder "node.exe"
  $NpmCli = Join-Path $NodeFolder "node_modules\npm\bin\npm-cli.js"
  if (-not (Test-Path $NodeExe) -or -not (Test-Path $NpmCli)) { Fail "El paquete temporal de Node.js no contiene npm." }

  $env:npm_config_cache = Join-Path $Tools "npm-cache"
  & $NodeExe $NpmCli install --prefix $Root --omit=dev --no-audit --no-fund --no-progress
  if ($LASTEXITCODE -ne 0) { Fail "No se pudieron instalar las dependencias de Trabajodor en la USB." }

  # El binario Linux se conserva en caché y se extrae durante la preparación Linux.
  $NodeCache = Join-Path $Cache "node-linux.tar.xz"
  Download-Verified "$NodeBase/$NodeLinux" $NodeCache "SHA256" $LinuxHash
  Save-Text (Join-Path $Cache "node-linux.meta") "$Version|$NodeLinux|$LinuxHash"

  # llama.cpp CPU x64: elegir un release publicado que incluya el binario Linux y el digest verificable.
  Write-Host ""
  Write-Host "[2/5] Preparando el motor de IA portable..."
  $Releases = Invoke-RestMethod -Uri "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=30" -Headers @{ "User-Agent"="Trabajodor-USB"; "Accept"="application/vnd.github+json" }
  $Selected = $null
  foreach ($Item in $Releases) {
    $Asset = $Item.assets | Where-Object { $_.name -match "^llama-b[0-9]+-bin-ubuntu-x64\.tar\.gz$" -and $_.digest -match "^sha256:" } | Select-Object -First 1
    if ($Asset) { $Selected = [pscustomobject]@{ Tag=$Item.tag_name; Asset=$Asset }; break }
  }
  if (-not $Selected) { Fail "No se encontró una versión de llama.cpp con archivo Linux x64 y SHA-256 publicado." }
  $LlamaCache = Join-Path $Cache "llama-linux.tar.gz"
  Download-Verified $Selected.Asset.browser_download_url $LlamaCache "SHA256" ($Selected.Asset.digest -replace "^sha256:","")
  Save-Text (Join-Path $Cache "llama-linux.meta") "$($Selected.Tag)|$($Selected.Asset.name)|$($Selected.Asset.digest -replace '^sha256:','')"

  # Modelo Qwen3 4B Q4_K_M: solo CPU, sin instalar Ollama.
  Write-Host ""
  Write-Host "[3/5] Descargando el modelo Qwen3 4B..."
  $Model = Join-Path $Models "Qwen3-4B-Q4_K_M.gguf"
  $ModelSha = "7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5"
  if (-not (Test-Path $Model) -or (Get-FileHash -LiteralPath $Model -Algorithm SHA256).Hash.ToLowerInvariant() -ne $ModelSha) {
    Download-Verified "https://huggingface.co/Qwen/Qwen3-4B-GGUF/resolve/main/Qwen3-4B-Q4_K_M.gguf" $Model "SHA256" $ModelSha
  } else { Write-Host "Qwen3 ya está descargado y verificado." -ForegroundColor Green }

  # QEMU-AppImage comunitaria: el runtime no requiere FUSE según el README del empaquetador.
  Write-Host ""
  Write-Host "[4/5] Preparando QEMU portable..."
  $QemuRelease = Invoke-RestMethod -Uri "https://api.github.com/repos/pkgforge-dev/QEMU-AppImage/releases/latest" -Headers @{ "User-Agent"="Trabajodor-USB"; "Accept"="application/vnd.github+json" }
  $QemuAsset = $QemuRelease.assets | Where-Object { $_.name -match "^QEMU-[0-9.]+-[0-9]+-anylinux-x86_64\.AppImage$" } | Select-Object -First 1
  if (-not $QemuAsset -or $QemuAsset.digest -notmatch "^sha256:") { Fail "No se encontró el paquete QEMU x86_64 esperado con digest." }
  $QemuDir = Join-Path $Tools "qemu"
  $QemuApp = Join-Path $QemuDir "QEMU-x86_64.AppImage"
  Download-Verified $QemuAsset.browser_download_url $QemuApp "SHA256" ($QemuAsset.digest -replace "^sha256:","")
  Save-Text (Join-Path $Cache "qemu.meta") "$($QemuRelease.tag_name)|$($QemuAsset.name)|$($QemuAsset.digest -replace '^sha256:','')"

  # Debian DVD-1, instalación offline; validar contra SHA512SUMS oficial.
  Write-Host ""
  Write-Host "[5/5] Descargando Debian para el ordenador virtual..."
  $DebianBase = "https://cdimage.debian.org/debian-cd/current/amd64/iso-dvd"
  $Listing = (Invoke-WebRequest -Uri "$DebianBase/" -Headers @{ "User-Agent"="Trabajodor-USB" }).Content
  $IsoMatches = [regex]::Matches($Listing, "debian-[0-9.]+-amd64-DVD-1\.iso") | ForEach-Object { $_.Value } | Select-Object -Unique
  $IsoName = $IsoMatches | Sort-Object -Descending | Select-Object -First 1
  if (-not $IsoName) { Fail "No se pudo identificar la ISO DVD-1 de Debian." }
  $Sums512 = (Invoke-WebRequest -Uri "$DebianBase/SHA512SUMS" -Headers @{ "User-Agent"="Trabajodor-USB" }).Content
  if (-not $IsoLine) { Fail "La ISO Debian no figura en SHA512SUMS." }
  $IsoSha = (($IsoLine.Trim() -split "\s+")[0]).ToLowerInvariant()
  $IsoPath = Join-Path $VmData "debian-install.iso"
  if (-not (Test-Path $IsoPath) -or (Get-FileHash -LiteralPath $IsoPath -Algorithm SHA512).Hash.ToLowerInvariant() -ne $IsoSha) {
    Download-Verified "$DebianBase/$IsoName" $IsoPath "SHA512" $IsoSha
  } else { Write-Host "Debian DVD-1 ya está descargado y verificado." -ForegroundColor Green }
  Save-Text (Join-Path $Cache "debian-iso.meta") "$IsoName|$IsoSha"

  Write-Host ""
  Write-Host "PREPARACIÓN WINDOWS COMPLETADA" -ForegroundColor Green
  Write-Host "USB: $Root"
  Write-Host "Node.js LTS: $Version (Linux portable cacheada)"
  Write-Host "Qwen3 4B Q4_K_M: verificado"
  Write-Host "QEMU: AppImage comunitaria verificada"
  Write-Host "Debian DVD-1: verificado"
  Write-Host "En EducaAndOS ejecuta: bash PREPARAR_EDUCAANDOS.sh y luego bash INICIAR_EDUCAANDOS.sh"
  Write-Host "Ollama no es necesario; no se instala nada globalmente."
}
finally {
  Remove-Item $Temp -Recurse -Force -ErrorAction SilentlyContinue
}

  $WinPattern = '^\s*([a-fA-F0-9]{64})\s+\*?' + [regex]::Escape($NodeWin) + '\s*$'
  $WinLine = $Sums.Content -split "\r?\n" | Where-Object { $_ -match $WinPattern } | Select-Object -First 1
  $LinuxPattern = '^\s*([a-fA-F0-9]{64})\s+\*?' + [regex]::Escape($NodeLinux) + '\s*$'
  $LinuxLine = $Sums.Content -split "\r?\n" | Where-Object { $_ -match $LinuxPattern } | Select-Object -First 1
  if (-not $WinLine -or -not $LinuxLine) { Fail "No se encontraron las sumas oficiales de Node.js." }
  $WinHash = (($WinLine.Trim() -split "\s+")[0]).ToLowerInvariant()
  $LinuxHash = (($LinuxLine.Trim() -split "\s+")[0]).ToLowerInvariant()

  $NodeZip = Join-Path $Temp $NodeWin
  New-Item -ItemType Directory -Force -Path $Temp | Out-Null
  Download-Verified "$NodeBase/$NodeWin" $NodeZip "SHA256" $WinHash
  $ExtractWin = Join-Path $Temp "node-win"
  Expand-Archive -LiteralPath $NodeZip -DestinationPath $ExtractWin -Force
  $NodeFolder = Join-Path $ExtractWin "node-$Version-win-x64"
  $NodeExe = Join-Path $NodeFolder "node.exe"
  $NpmCli = Join-Path $NodeFolder "node_modules\npm\bin\npm-cli.js"
  if (-not (Test-Path $NodeExe) -or -not (Test-Path $NpmCli)) { Fail "El paquete temporal de Node.js no contiene npm." }

  $env:npm_config_cache = Join-Path $Tools "npm-cache"
  & $NodeExe $NpmCli install --prefix $Root --omit=dev --no-audit --no-fund --no-progress
  if ($LASTEXITCODE -ne 0) { Fail "No se pudieron instalar las dependencias de Trabajodor en la USB." }

  # El binario Linux se conserva en caché y se extrae durante la preparación Linux.
  $NodeCache = Join-Path $Cache "node-linux.tar.xz"
  Download-Verified "$NodeBase/$NodeLinux" $NodeCache "SHA256" $LinuxHash
  Save-Text (Join-Path $Cache "node-linux.meta") "$Version|$NodeLinux|$LinuxHash"

  # llama.cpp CPU x64: elegir un release publicado que incluya el binario Linux y el digest verificable.
  Write-Host ""
  Write-Host "[2/5] Preparando el motor de IA portable..."
  $Releases = Invoke-RestMethod -Uri "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=30" -Headers @{ "User-Agent"="Trabajodor-USB"; "Accept"="application/vnd.github+json" }
  $Selected = $null
  foreach ($Item in $Releases) {
    $Asset = $Item.assets | Where-Object { $_.name -match "^llama-b[0-9]+-bin-ubuntu-x64\.tar\.gz$" -and $_.digest -match "^sha256:" } | Select-Object -First 1
    if ($Asset) { $Selected = [pscustomobject]@{ Tag=$Item.tag_name; Asset=$Asset }; break }
  }
  if (-not $Selected) { Fail "No se encontró una versión de llama.cpp con archivo Linux x64 y SHA-256 publicado." }
  $LlamaCache = Join-Path $Cache "llama-linux.tar.gz"
  Download-Verified $Selected.Asset.browser_download_url $LlamaCache "SHA256" ($Selected.Asset.digest -replace "^sha256:","")
  Save-Text (Join-Path $Cache "llama-linux.meta") "$($Selected.Tag)|$($Selected.Asset.name)|$($Selected.Asset.digest -replace '^sha256:','')"

  # Modelo Qwen3 4B Q4_K_M: solo CPU, sin instalar Ollama.
  Write-Host ""
  Write-Host "[3/5] Descargando el modelo Qwen3 4B..."
  $Model = Join-Path $Models "Qwen3-4B-Q4_K_M.gguf"
  $ModelSha = "7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5"
  if (-not (Test-Path $Model) -or (Get-FileHash -LiteralPath $Model -Algorithm SHA256).Hash.ToLowerInvariant() -ne $ModelSha) {
    Download-Verified "https://huggingface.co/Qwen/Qwen3-4B-GGUF/resolve/main/Qwen3-4B-Q4_K_M.gguf" $Model "SHA256" $ModelSha
  } else { Write-Host "Qwen3 ya está descargado y verificado." -ForegroundColor Green }

  # QEMU-AppImage comunitaria: el runtime no requiere FUSE según el README del empaquetador.
  Write-Host ""
  Write-Host "[4/5] Preparando QEMU portable..."
  $QemuRelease = Invoke-RestMethod -Uri "https://api.github.com/repos/pkgforge-dev/QEMU-AppImage/releases/latest" -Headers @{ "User-Agent"="Trabajodor-USB"; "Accept"="application/vnd.github+json" }
  $QemuAsset = $QemuRelease.assets | Where-Object { $_.name -match "^QEMU-[0-9.]+-[0-9]+-anylinux-x86_64\.AppImage$" } | Select-Object -First 1
  if (-not $QemuAsset -or $QemuAsset.digest -notmatch "^sha256:") { Fail "No se encontró el paquete QEMU x86_64 esperado con digest." }
  $QemuDir = Join-Path $Tools "qemu"
  $QemuApp = Join-Path $QemuDir "QEMU-x86_64.AppImage"
  Download-Verified $QemuAsset.browser_download_url $QemuApp "SHA256" ($QemuAsset.digest -replace "^sha256:","")
  Save-Text (Join-Path $Cache "qemu.meta") "$($QemuRelease.tag_name)|$($QemuAsset.name)|$($QemuAsset.digest -replace '^sha256:','')"

  # Debian DVD-1, instalación offline; validar contra SHA512SUMS oficial.
  Write-Host ""
  Write-Host "[5/5] Descargando Debian para el ordenador virtual..."
  $DebianBase = "https://cdimage.debian.org/debian-cd/current/amd64/iso-dvd"
  $Listing = (Invoke-WebRequest -Uri "$DebianBase/" -Headers @{ "User-Agent"="Trabajodor-USB" }).Content
  $IsoMatches = [regex]::Matches($Listing, "debian-[0-9.]+-amd64-DVD-1\.iso") | ForEach-Object { $_.Value } | Select-Object -Unique
  $IsoName = $IsoMatches | Sort-Object -Descending | Select-Object -First 1
  if (-not $IsoName) { Fail "No se pudo identificar la ISO DVD-1 de Debian." }
  $Sums512 = (Invoke-WebRequest -Uri "$DebianBase/SHA512SUMS" -Headers @{ "User-Agent"="Trabajodor-USB" }).Content
  $IsoPattern = '^\s*([a-fA-F0-9]{128})\s+\*?' + [regex]::Escape($IsoName) + '\s*$'
  $IsoLine = $Sums512 -split "\r?\n" | Where-Object { $_ -match $IsoPattern } | Select-Object -First 1
  if (-not $IsoLine) { Fail "La ISO Debian no figura en SHA512SUMS." }
  $IsoSha = (($IsoLine.Trim() -split "\s+")[0]).ToLowerInvariant()
  $IsoPath = Join-Path $VmData "debian-install.iso"
  if (-not (Test-Path $IsoPath) -or (Get-FileHash -LiteralPath $IsoPath -Algorithm SHA512).Hash.ToLowerInvariant() -ne $IsoSha) {
    Download-Verified "$DebianBase/$IsoName" $IsoPath "SHA512" $IsoSha
  } else { Write-Host "Debian DVD-1 ya está descargado y verificado." -ForegroundColor Green }
  Save-Text (Join-Path $Cache "debian-iso.meta") "$IsoName|$IsoSha"

  Write-Host ""
  Write-Host "PREPARACIÓN WINDOWS COMPLETADA" -ForegroundColor Green
  Write-Host "USB: $Root"
  Write-Host "Node.js LTS: $Version (Linux portable cacheada)"
  Write-Host "Qwen3 4B Q4_K_M: verificado"
  Write-Host "QEMU: AppImage comunitaria verificada"
  Write-Host "Debian DVD-1: verificado"
  Write-Host "En EducaAndOS ejecuta: bash PREPARAR_EDUCAANDOS.sh y luego bash INICIAR_EDUCAANDOS.sh"
  Write-Host "Ollama no es necesario; no se instala nada globalmente."
}
finally {
  Remove-Item $Temp -Recurse -Force -ErrorAction SilentlyContinue
}

  $LinuxPattern = '^\s*([a-fA-F0-9]{64})\s+\*?' + [regex]::Escape($NodeLinux) + '\s*$'
  $LinuxLine = $Sums.Content -split "\r?\n" | Where-Object { $_ -match $LinuxPattern } | Select-Object -First 1
  if (-not $WinLine -or -not $LinuxLine) { Fail "No se encontraron las sumas oficiales de Node.js." }
  $WinHash = (($WinLine.Trim() -split "\s+")[0]).ToLowerInvariant()
  $LinuxHash = (($LinuxLine.Trim() -split "\s+")[0]).ToLowerInvariant()

  $NodeZip = Join-Path $Temp $NodeWin
  New-Item -ItemType Directory -Force -Path $Temp | Out-Null
  Download-Verified "$NodeBase/$NodeWin" $NodeZip "SHA256" $WinHash
  $ExtractWin = Join-Path $Temp "node-win"
  Expand-Archive -LiteralPath $NodeZip -DestinationPath $ExtractWin -Force
  $NodeFolder = Join-Path $ExtractWin "node-$Version-win-x64"
  $NodeExe = Join-Path $NodeFolder "node.exe"
  $NpmCli = Join-Path $NodeFolder "node_modules\npm\bin\npm-cli.js"
  if (-not (Test-Path $NodeExe) -or -not (Test-Path $NpmCli)) { Fail "El paquete temporal de Node.js no contiene npm." }

  $env:npm_config_cache = Join-Path $Tools "npm-cache"
  & $NodeExe $NpmCli install --prefix $Root --omit=dev --no-audit --no-fund --no-progress
  if ($LASTEXITCODE -ne 0) { Fail "No se pudieron instalar las dependencias de Trabajodor en la USB." }

  # El binario Linux se conserva en caché y se extrae durante la preparación Linux.
  $NodeCache = Join-Path $Cache "node-linux.tar.xz"
  Download-Verified "$NodeBase/$NodeLinux" $NodeCache "SHA256" $LinuxHash
  Save-Text (Join-Path $Cache "node-linux.meta") "$Version|$NodeLinux|$LinuxHash"

  # llama.cpp CPU x64: elegir un release publicado que incluya el binario Linux y el digest verificable.
  Write-Host ""
  Write-Host "[2/5] Preparando el motor de IA portable..."
  $Releases = Invoke-RestMethod -Uri "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=30" -Headers @{ "User-Agent"="Trabajodor-USB"; "Accept"="application/vnd.github+json" }
  $Selected = $null
  foreach ($Item in $Releases) {
    $Asset = $Item.assets | Where-Object { $_.name -match "^llama-b[0-9]+-bin-ubuntu-x64\.tar\.gz$" -and $_.digest -match "^sha256:" } | Select-Object -First 1
    if ($Asset) { $Selected = [pscustomobject]@{ Tag=$Item.tag_name; Asset=$Asset }; break }
  }
  if (-not $Selected) { Fail "No se encontró una versión de llama.cpp con archivo Linux x64 y SHA-256 publicado." }
  $LlamaCache = Join-Path $Cache "llama-linux.tar.gz"
  Download-Verified $Selected.Asset.browser_download_url $LlamaCache "SHA256" ($Selected.Asset.digest -replace "^sha256:","")
  Save-Text (Join-Path $Cache "llama-linux.meta") "$($Selected.Tag)|$($Selected.Asset.name)|$($Selected.Asset.digest -replace '^sha256:','')"

  # Modelo Qwen3 4B Q4_K_M: solo CPU, sin instalar Ollama.
  Write-Host ""
  Write-Host "[3/5] Descargando el modelo Qwen3 4B..."
  $Model = Join-Path $Models "Qwen3-4B-Q4_K_M.gguf"
  $ModelSha = "7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5"
  if (-not (Test-Path $Model) -or (Get-FileHash -LiteralPath $Model -Algorithm SHA256).Hash.ToLowerInvariant() -ne $ModelSha) {
    Download-Verified "https://huggingface.co/Qwen/Qwen3-4B-GGUF/resolve/main/Qwen3-4B-Q4_K_M.gguf" $Model "SHA256" $ModelSha
  } else { Write-Host "Qwen3 ya está descargado y verificado." -ForegroundColor Green }

  # QEMU-AppImage comunitaria: el runtime no requiere FUSE según el README del empaquetador.
  Write-Host ""
  Write-Host "[4/5] Preparando QEMU portable..."
  $QemuRelease = Invoke-RestMethod -Uri "https://api.github.com/repos/pkgforge-dev/QEMU-AppImage/releases/latest" -Headers @{ "User-Agent"="Trabajodor-USB"; "Accept"="application/vnd.github+json" }
  $QemuAsset = $QemuRelease.assets | Where-Object { $_.name -match "^QEMU-[0-9.]+-[0-9]+-anylinux-x86_64\.AppImage$" } | Select-Object -First 1
  if (-not $QemuAsset -or $QemuAsset.digest -notmatch "^sha256:") { Fail "No se encontró el paquete QEMU x86_64 esperado con digest." }
  $QemuDir = Join-Path $Tools "qemu"
  $QemuApp = Join-Path $QemuDir "QEMU-x86_64.AppImage"
  Download-Verified $QemuAsset.browser_download_url $QemuApp "SHA256" ($QemuAsset.digest -replace "^sha256:","")
  Save-Text (Join-Path $Cache "qemu.meta") "$($QemuRelease.tag_name)|$($QemuAsset.name)|$($QemuAsset.digest -replace '^sha256:','')"

  # Debian DVD-1, instalación offline; validar contra SHA512SUMS oficial.
  Write-Host ""
  Write-Host "[5/5] Descargando Debian para el ordenador virtual..."
  $DebianBase = "https://cdimage.debian.org/debian-cd/current/amd64/iso-dvd"
  $Listing = (Invoke-WebRequest -Uri "$DebianBase/" -Headers @{ "User-Agent"="Trabajodor-USB" }).Content
  $IsoMatches = [regex]::Matches($Listing, "debian-[0-9.]+-amd64-DVD-1\.iso") | ForEach-Object { $_.Value } | Select-Object -Unique
  $IsoName = $IsoMatches | Sort-Object -Descending | Select-Object -First 1
  if (-not $IsoName) { Fail "No se pudo identificar la ISO DVD-1 de Debian." }
  $Sums512 = (Invoke-WebRequest -Uri "$DebianBase/SHA512SUMS" -Headers @{ "User-Agent"="Trabajodor-USB" }).Content
  $IsoPattern = '^\s*([a-fA-F0-9]{128})\s+\*?' + [regex]::Escape($IsoName) + '\s*$'
  $IsoLine = $Sums512 -split "\r?\n" | Where-Object { $_ -match $IsoPattern } | Select-Object -First 1
  if (-not $IsoLine) { Fail "La ISO Debian no figura en SHA512SUMS." }
  $IsoSha = (($IsoLine.Trim() -split "\s+")[0]).ToLowerInvariant()
  $IsoPath = Join-Path $VmData "debian-install.iso"
  if (-not (Test-Path $IsoPath) -or (Get-FileHash -LiteralPath $IsoPath -Algorithm SHA512).Hash.ToLowerInvariant() -ne $IsoSha) {
    Download-Verified "$DebianBase/$IsoName" $IsoPath "SHA512" $IsoSha
  } else { Write-Host "Debian DVD-1 ya está descargado y verificado." -ForegroundColor Green }
  Save-Text (Join-Path $Cache "debian-iso.meta") "$IsoName|$IsoSha"

  Write-Host ""
  Write-Host "PREPARACIÓN WINDOWS COMPLETADA" -ForegroundColor Green
  Write-Host "USB: $Root"
  Write-Host "Node.js LTS: $Version (Linux portable cacheada)"
  Write-Host "Qwen3 4B Q4_K_M: verificado"
  Write-Host "QEMU: AppImage comunitaria verificada"
  Write-Host "Debian DVD-1: verificado"
  Write-Host "En EducaAndOS ejecuta: bash PREPARAR_EDUCAANDOS.sh y luego bash INICIAR_EDUCAANDOS.sh"
  Write-Host "Ollama no es necesario; no se instala nada globalmente."
}
finally {
  Remove-Item $Temp -Recurse -Force -ErrorAction SilentlyContinue
}

  $WinPattern = '^\s*([a-fA-F0-9]{64})\s+\*?' + [regex]::Escape($NodeWin) + '\s*$'
  $WinLine = $Sums.Content -split "\r?\n" | Where-Object { $_ -match $WinPattern } | Select-Object -First 1
  $LinuxPattern = '^\s*([a-fA-F0-9]{64})\s+\*?' + [regex]::Escape($NodeLinux) + '\s*$'
  $LinuxLine = $Sums.Content -split "\r?\n" | Where-Object { $_ -match $LinuxPattern } | Select-Object -First 1
  if (-not $WinLine -or -not $LinuxLine) { Fail "No se encontraron las sumas oficiales de Node.js." }
  $WinHash = (($WinLine.Trim() -split "\s+")[0]).ToLowerInvariant()
  $LinuxHash = (($LinuxLine.Trim() -split "\s+")[0]).ToLowerInvariant()

  $NodeZip = Join-Path $Temp $NodeWin
  New-Item -ItemType Directory -Force -Path $Temp | Out-Null
  Download-Verified "$NodeBase/$NodeWin" $NodeZip "SHA256" $WinHash
  $ExtractWin = Join-Path $Temp "node-win"
  Expand-Archive -LiteralPath $NodeZip -DestinationPath $ExtractWin -Force
  $NodeFolder = Join-Path $ExtractWin "node-$Version-win-x64"
  $NodeExe = Join-Path $NodeFolder "node.exe"
  $NpmCli = Join-Path $NodeFolder "node_modules\npm\bin\npm-cli.js"
  if (-not (Test-Path $NodeExe) -or -not (Test-Path $NpmCli)) { Fail "El paquete temporal de Node.js no contiene npm." }

  $env:npm_config_cache = Join-Path $Tools "npm-cache"
  & $NodeExe $NpmCli install --prefix $Root --omit=dev --no-audit --no-fund --no-progress
  if ($LASTEXITCODE -ne 0) { Fail "No se pudieron instalar las dependencias de Trabajodor en la USB." }

  # El binario Linux se conserva en caché y se extrae durante la preparación Linux.
  $NodeCache = Join-Path $Cache "node-linux.tar.xz"
  Download-Verified "$NodeBase/$NodeLinux" $NodeCache "SHA256" $LinuxHash
  Save-Text (Join-Path $Cache "node-linux.meta") "$Version|$NodeLinux|$LinuxHash"

  # llama.cpp CPU x64: elegir un release publicado que incluya el binario Linux y el digest verificable.
  Write-Host ""
  Write-Host "[2/5] Preparando el motor de IA portable..."
  $Releases = Invoke-RestMethod -Uri "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=30" -Headers @{ "User-Agent"="Trabajodor-USB"; "Accept"="application/vnd.github+json" }
  $Selected = $null
  foreach ($Item in $Releases) {
    $Asset = $Item.assets | Where-Object { $_.name -match "^llama-b[0-9]+-bin-ubuntu-x64\.tar\.gz$" -and $_.digest -match "^sha256:" } | Select-Object -First 1
    if ($Asset) { $Selected = [pscustomobject]@{ Tag=$Item.tag_name; Asset=$Asset }; break }
  }
  if (-not $Selected) { Fail "No se encontró una versión de llama.cpp con archivo Linux x64 y SHA-256 publicado." }
  $LlamaCache = Join-Path $Cache "llama-linux.tar.gz"
  Download-Verified $Selected.Asset.browser_download_url $LlamaCache "SHA256" ($Selected.Asset.digest -replace "^sha256:","")
  Save-Text (Join-Path $Cache "llama-linux.meta") "$($Selected.Tag)|$($Selected.Asset.name)|$($Selected.Asset.digest -replace '^sha256:','')"

  # Modelo Qwen3 4B Q4_K_M: solo CPU, sin instalar Ollama.
  Write-Host ""
  Write-Host "[3/5] Descargando el modelo Qwen3 4B..."
  $Model = Join-Path $Models "Qwen3-4B-Q4_K_M.gguf"
  $ModelSha = "7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5"
  if (-not (Test-Path $Model) -or (Get-FileHash -LiteralPath $Model -Algorithm SHA256).Hash.ToLowerInvariant() -ne $ModelSha) {
    Download-Verified "https://huggingface.co/Qwen/Qwen3-4B-GGUF/resolve/main/Qwen3-4B-Q4_K_M.gguf" $Model "SHA256" $ModelSha
  } else { Write-Host "Qwen3 ya está descargado y verificado." -ForegroundColor Green }

  # QEMU-AppImage comunitaria: el runtime no requiere FUSE según el README del empaquetador.
  Write-Host ""
  Write-Host "[4/5] Preparando QEMU portable..."
  $QemuRelease = Invoke-RestMethod -Uri "https://api.github.com/repos/pkgforge-dev/QEMU-AppImage/releases/latest" -Headers @{ "User-Agent"="Trabajodor-USB"; "Accept"="application/vnd.github+json" }
  $QemuAsset = $QemuRelease.assets | Where-Object { $_.name -match "^QEMU-[0-9.]+-[0-9]+-anylinux-x86_64\.AppImage$" } | Select-Object -First 1
  if (-not $QemuAsset -or $QemuAsset.digest -notmatch "^sha256:") { Fail "No se encontró el paquete QEMU x86_64 esperado con digest." }
  $QemuDir = Join-Path $Tools "qemu"
  $QemuApp = Join-Path $QemuDir "QEMU-x86_64.AppImage"
  Download-Verified $QemuAsset.browser_download_url $QemuApp "SHA256" ($QemuAsset.digest -replace "^sha256:","")
  Save-Text (Join-Path $Cache "qemu.meta") "$($QemuRelease.tag_name)|$($QemuAsset.name)|$($QemuAsset.digest -replace '^sha256:','')"

  # Debian DVD-1, instalación offline; validar contra SHA512SUMS oficial.
  Write-Host ""
  Write-Host "[5/5] Descargando Debian para el ordenador virtual..."
  $DebianBase = "https://cdimage.debian.org/debian-cd/current/amd64/iso-dvd"
  $Listing = (Invoke-WebRequest -Uri "$DebianBase/" -Headers @{ "User-Agent"="Trabajodor-USB" }).Content
  $IsoMatches = [regex]::Matches($Listing, "debian-[0-9.]+-amd64-DVD-1\.iso") | ForEach-Object { $_.Value } | Select-Object -Unique
  $IsoName = $IsoMatches | Sort-Object -Descending | Select-Object -First 1
  if (-not $IsoName) { Fail "No se pudo identificar la ISO DVD-1 de Debian." }
  $Sums512 = (Invoke-WebRequest -Uri "$DebianBase/SHA512SUMS" -Headers @{ "User-Agent"="Trabajodor-USB" }).Content
  $IsoPattern = '^\s*([a-fA-F0-9]{128})\s+\*?' + [regex]::Escape($IsoName) + '\s*$'
  $IsoLine = $Sums512 -split "\r?\n" | Where-Object { $_ -match $IsoPattern } | Select-Object -First 1
  if (-not $IsoLine) { Fail "La ISO Debian no figura en SHA512SUMS." }
  $IsoSha = (($IsoLine.Trim() -split "\s+")[0]).ToLowerInvariant()
  $IsoPath = Join-Path $VmData "debian-install.iso"
  if (-not (Test-Path $IsoPath) -or (Get-FileHash -LiteralPath $IsoPath -Algorithm SHA512).Hash.ToLowerInvariant() -ne $IsoSha) {
    Download-Verified "$DebianBase/$IsoName" $IsoPath "SHA512" $IsoSha
  } else { Write-Host "Debian DVD-1 ya está descargado y verificado." -ForegroundColor Green }
  Save-Text (Join-Path $Cache "debian-iso.meta") "$IsoName|$IsoSha"

  Write-Host ""
  Write-Host "PREPARACIÓN WINDOWS COMPLETADA" -ForegroundColor Green
  Write-Host "USB: $Root"
  Write-Host "Node.js LTS: $Version (Linux portable cacheada)"
  Write-Host "Qwen3 4B Q4_K_M: verificado"
  Write-Host "QEMU: AppImage comunitaria verificada"
  Write-Host "Debian DVD-1: verificado"
  Write-Host "En EducaAndOS ejecuta: bash PREPARAR_EDUCAANDOS.sh y luego bash INICIAR_EDUCAANDOS.sh"
  Write-Host "Ollama no es necesario; no se instala nada globalmente."
}
finally {
  Remove-Item $Temp -Recurse -Force -ErrorAction SilentlyContinue
}

  $IsoPattern = '^\s*([a-fA-F0-9]{128})\s+\*?' + [regex]::Escape($IsoName) + '\s*$'
  $IsoLine = $Sums512 -split "\r?\n" | Where-Object { $_ -match $IsoPattern } | Select-Object -First 1
  if (-not $IsoLine) { Fail "La ISO Debian no figura en SHA512SUMS." }
  $IsoSha = (($IsoLine.Trim() -split "\s+")[0]).ToLowerInvariant()
  $IsoPath = Join-Path $VmData "debian-install.iso"
  if (-not (Test-Path $IsoPath) -or (Get-FileHash -LiteralPath $IsoPath -Algorithm SHA512).Hash.ToLowerInvariant() -ne $IsoSha) {
    Download-Verified "$DebianBase/$IsoName" $IsoPath "SHA512" $IsoSha
  } else { Write-Host "Debian DVD-1 ya está descargado y verificado." -ForegroundColor Green }
  Save-Text (Join-Path $Cache "debian-iso.meta") "$IsoName|$IsoSha"

  Write-Host ""
  Write-Host "PREPARACIÓN WINDOWS COMPLETADA" -ForegroundColor Green
  Write-Host "USB: $Root"
  Write-Host "Node.js LTS: $Version (Linux portable cacheada)"
  Write-Host "Qwen3 4B Q4_K_M: verificado"
  Write-Host "QEMU: AppImage comunitaria verificada"
  Write-Host "Debian DVD-1: verificado"
  Write-Host "En EducaAndOS ejecuta: bash PREPARAR_EDUCAANDOS.sh y luego bash INICIAR_EDUCAANDOS.sh"
  Write-Host "Ollama no es necesario; no se instala nada globalmente."
}
finally {
  Remove-Item $Temp -Recurse -Force -ErrorAction SilentlyContinue
}

  $WinPattern = '^\s*([a-fA-F0-9]{64})\s+\*?' + [regex]::Escape($NodeWin) + '\s*$'
  $WinLine = $Sums.Content -split "\r?\n" | Where-Object { $_ -match $WinPattern } | Select-Object -First 1
  $LinuxPattern = '^\s*([a-fA-F0-9]{64})\s+\*?' + [regex]::Escape($NodeLinux) + '\s*$'
  $LinuxLine = $Sums.Content -split "\r?\n" | Where-Object { $_ -match $LinuxPattern } | Select-Object -First 1
  if (-not $WinLine -or -not $LinuxLine) { Fail "No se encontraron las sumas oficiales de Node.js." }
  $WinHash = (($WinLine.Trim() -split "\s+")[0]).ToLowerInvariant()
  $LinuxHash = (($LinuxLine.Trim() -split "\s+")[0]).ToLowerInvariant()

  $NodeZip = Join-Path $Temp $NodeWin
  New-Item -ItemType Directory -Force -Path $Temp | Out-Null
  Download-Verified "$NodeBase/$NodeWin" $NodeZip "SHA256" $WinHash
  $ExtractWin = Join-Path $Temp "node-win"
  Expand-Archive -LiteralPath $NodeZip -DestinationPath $ExtractWin -Force
  $NodeFolder = Join-Path $ExtractWin "node-$Version-win-x64"
  $NodeExe = Join-Path $NodeFolder "node.exe"
  $NpmCli = Join-Path $NodeFolder "node_modules\npm\bin\npm-cli.js"
  if (-not (Test-Path $NodeExe) -or -not (Test-Path $NpmCli)) { Fail "El paquete temporal de Node.js no contiene npm." }

  $env:npm_config_cache = Join-Path $Tools "npm-cache"
  & $NodeExe $NpmCli install --prefix $Root --omit=dev --no-audit --no-fund --no-progress
  if ($LASTEXITCODE -ne 0) { Fail "No se pudieron instalar las dependencias de Trabajodor en la USB." }

  # El binario Linux se conserva en caché y se extrae durante la preparación Linux.
  $NodeCache = Join-Path $Cache "node-linux.tar.xz"
  Download-Verified "$NodeBase/$NodeLinux" $NodeCache "SHA256" $LinuxHash
  Save-Text (Join-Path $Cache "node-linux.meta") "$Version|$NodeLinux|$LinuxHash"

  # llama.cpp CPU x64: elegir un release publicado que incluya el binario Linux y el digest verificable.
  Write-Host ""
  Write-Host "[2/5] Preparando el motor de IA portable..."
  $Releases = Invoke-RestMethod -Uri "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=30" -Headers @{ "User-Agent"="Trabajodor-USB"; "Accept"="application/vnd.github+json" }
  $Selected = $null
  foreach ($Item in $Releases) {
    $Asset = $Item.assets | Where-Object { $_.name -match "^llama-b[0-9]+-bin-ubuntu-x64\.tar\.gz$" -and $_.digest -match "^sha256:" } | Select-Object -First 1
    if ($Asset) { $Selected = [pscustomobject]@{ Tag=$Item.tag_name; Asset=$Asset }; break }
  }
  if (-not $Selected) { Fail "No se encontró una versión de llama.cpp con archivo Linux x64 y SHA-256 publicado." }
  $LlamaCache = Join-Path $Cache "llama-linux.tar.gz"
  Download-Verified $Selected.Asset.browser_download_url $LlamaCache "SHA256" ($Selected.Asset.digest -replace "^sha256:","")
  Save-Text (Join-Path $Cache "llama-linux.meta") "$($Selected.Tag)|$($Selected.Asset.name)|$($Selected.Asset.digest -replace '^sha256:','')"

  # Modelo Qwen3 4B Q4_K_M: solo CPU, sin instalar Ollama.
  Write-Host ""
  Write-Host "[3/5] Descargando el modelo Qwen3 4B..."
  $Model = Join-Path $Models "Qwen3-4B-Q4_K_M.gguf"
  $ModelSha = "7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5"
  if (-not (Test-Path $Model) -or (Get-FileHash -LiteralPath $Model -Algorithm SHA256).Hash.ToLowerInvariant() -ne $ModelSha) {
    Download-Verified "https://huggingface.co/Qwen/Qwen3-4B-GGUF/resolve/main/Qwen3-4B-Q4_K_M.gguf" $Model "SHA256" $ModelSha
  } else { Write-Host "Qwen3 ya está descargado y verificado." -ForegroundColor Green }

  # QEMU-AppImage comunitaria: el runtime no requiere FUSE según el README del empaquetador.
  Write-Host ""
  Write-Host "[4/5] Preparando QEMU portable..."
  $QemuRelease = Invoke-RestMethod -Uri "https://api.github.com/repos/pkgforge-dev/QEMU-AppImage/releases/latest" -Headers @{ "User-Agent"="Trabajodor-USB"; "Accept"="application/vnd.github+json" }
  $QemuAsset = $QemuRelease.assets | Where-Object { $_.name -match "^QEMU-[0-9.]+-[0-9]+-anylinux-x86_64\.AppImage$" } | Select-Object -First 1
  if (-not $QemuAsset -or $QemuAsset.digest -notmatch "^sha256:") { Fail "No se encontró el paquete QEMU x86_64 esperado con digest." }
  $QemuDir = Join-Path $Tools "qemu"
  $QemuApp = Join-Path $QemuDir "QEMU-x86_64.AppImage"
  Download-Verified $QemuAsset.browser_download_url $QemuApp "SHA256" ($QemuAsset.digest -replace "^sha256:","")
  Save-Text (Join-Path $Cache "qemu.meta") "$($QemuRelease.tag_name)|$($QemuAsset.name)|$($QemuAsset.digest -replace '^sha256:','')"

  # Debian DVD-1, instalación offline; validar contra SHA512SUMS oficial.
  Write-Host ""
  Write-Host "[5/5] Descargando Debian para el ordenador virtual..."
  $DebianBase = "https://cdimage.debian.org/debian-cd/current/amd64/iso-dvd"
  $Listing = (Invoke-WebRequest -Uri "$DebianBase/" -Headers @{ "User-Agent"="Trabajodor-USB" }).Content
  $IsoMatches = [regex]::Matches($Listing, "debian-[0-9.]+-amd64-DVD-1\.iso") | ForEach-Object { $_.Value } | Select-Object -Unique
  $IsoName = $IsoMatches | Sort-Object -Descending | Select-Object -First 1
  if (-not $IsoName) { Fail "No se pudo identificar la ISO DVD-1 de Debian." }
  $Sums512 = (Invoke-WebRequest -Uri "$DebianBase/SHA512SUMS" -Headers @{ "User-Agent"="Trabajodor-USB" }).Content
  $IsoPattern = '^\s*([a-fA-F0-9]{128})\s+\*?' + [regex]::Escape($IsoName) + '\s*$'
  $IsoLine = $Sums512 -split "\r?\n" | Where-Object { $_ -match $IsoPattern } | Select-Object -First 1
  if (-not $IsoLine) { Fail "La ISO Debian no figura en SHA512SUMS." }
  $IsoSha = (($IsoLine.Trim() -split "\s+")[0]).ToLowerInvariant()
  $IsoPath = Join-Path $VmData "debian-install.iso"
  if (-not (Test-Path $IsoPath) -or (Get-FileHash -LiteralPath $IsoPath -Algorithm SHA512).Hash.ToLowerInvariant() -ne $IsoSha) {
    Download-Verified "$DebianBase/$IsoName" $IsoPath "SHA512" $IsoSha
  } else { Write-Host "Debian DVD-1 ya está descargado y verificado." -ForegroundColor Green }
  Save-Text (Join-Path $Cache "debian-iso.meta") "$IsoName|$IsoSha"

  Write-Host ""
  Write-Host "PREPARACIÓN WINDOWS COMPLETADA" -ForegroundColor Green
  Write-Host "USB: $Root"
  Write-Host "Node.js LTS: $Version (Linux portable cacheada)"
  Write-Host "Qwen3 4B Q4_K_M: verificado"
  Write-Host "QEMU: AppImage comunitaria verificada"
  Write-Host "Debian DVD-1: verificado"
  Write-Host "En EducaAndOS ejecuta: bash PREPARAR_EDUCAANDOS.sh y luego bash INICIAR_EDUCAANDOS.sh"
  Write-Host "Ollama no es necesario; no se instala nada globalmente."
}
finally {
  Remove-Item $Temp -Recurse -Force -ErrorAction SilentlyContinue
}

  $LinuxPattern = '^\s*([a-fA-F0-9]{64})\s+\*?' + [regex]::Escape($NodeLinux) + '\s*$'
  $LinuxLine = $Sums.Content -split "\r?\n" | Where-Object { $_ -match $LinuxPattern } | Select-Object -First 1
  if (-not $WinLine -or -not $LinuxLine) { Fail "No se encontraron las sumas oficiales de Node.js." }
  $WinHash = (($WinLine.Trim() -split "\s+")[0]).ToLowerInvariant()
  $LinuxHash = (($LinuxLine.Trim() -split "\s+")[0]).ToLowerInvariant()

  $NodeZip = Join-Path $Temp $NodeWin
  New-Item -ItemType Directory -Force -Path $Temp | Out-Null
  Download-Verified "$NodeBase/$NodeWin" $NodeZip "SHA256" $WinHash
  $ExtractWin = Join-Path $Temp "node-win"
  Expand-Archive -LiteralPath $NodeZip -DestinationPath $ExtractWin -Force
  $NodeFolder = Join-Path $ExtractWin "node-$Version-win-x64"
  $NodeExe = Join-Path $NodeFolder "node.exe"
  $NpmCli = Join-Path $NodeFolder "node_modules\npm\bin\npm-cli.js"
  if (-not (Test-Path $NodeExe) -or -not (Test-Path $NpmCli)) { Fail "El paquete temporal de Node.js no contiene npm." }

  $env:npm_config_cache = Join-Path $Tools "npm-cache"
  & $NodeExe $NpmCli install --prefix $Root --omit=dev --no-audit --no-fund --no-progress
  if ($LASTEXITCODE -ne 0) { Fail "No se pudieron instalar las dependencias de Trabajodor en la USB." }

  # El binario Linux se conserva en caché y se extrae durante la preparación Linux.
  $NodeCache = Join-Path $Cache "node-linux.tar.xz"
  Download-Verified "$NodeBase/$NodeLinux" $NodeCache "SHA256" $LinuxHash
  Save-Text (Join-Path $Cache "node-linux.meta") "$Version|$NodeLinux|$LinuxHash"

  # llama.cpp CPU x64: elegir un release publicado que incluya el binario Linux y el digest verificable.
  Write-Host ""
  Write-Host "[2/5] Preparando el motor de IA portable..."
  $Releases = Invoke-RestMethod -Uri "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=30" -Headers @{ "User-Agent"="Trabajodor-USB"; "Accept"="application/vnd.github+json" }
  $Selected = $null
  foreach ($Item in $Releases) {
    $Asset = $Item.assets | Where-Object { $_.name -match "^llama-b[0-9]+-bin-ubuntu-x64\.tar\.gz$" -and $_.digest -match "^sha256:" } | Select-Object -First 1
    if ($Asset) { $Selected = [pscustomobject]@{ Tag=$Item.tag_name; Asset=$Asset }; break }
  }
  if (-not $Selected) { Fail "No se encontró una versión de llama.cpp con archivo Linux x64 y SHA-256 publicado." }
  $LlamaCache = Join-Path $Cache "llama-linux.tar.gz"
  Download-Verified $Selected.Asset.browser_download_url $LlamaCache "SHA256" ($Selected.Asset.digest -replace "^sha256:","")
  Save-Text (Join-Path $Cache "llama-linux.meta") "$($Selected.Tag)|$($Selected.Asset.name)|$($Selected.Asset.digest -replace '^sha256:','')"

  # Modelo Qwen3 4B Q4_K_M: solo CPU, sin instalar Ollama.
  Write-Host ""
  Write-Host "[3/5] Descargando el modelo Qwen3 4B..."
  $Model = Join-Path $Models "Qwen3-4B-Q4_K_M.gguf"
  $ModelSha = "7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5"
  if (-not (Test-Path $Model) -or (Get-FileHash -LiteralPath $Model -Algorithm SHA256).Hash.ToLowerInvariant() -ne $ModelSha) {
    Download-Verified "https://huggingface.co/Qwen/Qwen3-4B-GGUF/resolve/main/Qwen3-4B-Q4_K_M.gguf" $Model "SHA256" $ModelSha
  } else { Write-Host "Qwen3 ya está descargado y verificado." -ForegroundColor Green }

  # QEMU-AppImage comunitaria: el runtime no requiere FUSE según el README del empaquetador.
  Write-Host ""
  Write-Host "[4/5] Preparando QEMU portable..."
  $QemuRelease = Invoke-RestMethod -Uri "https://api.github.com/repos/pkgforge-dev/QEMU-AppImage/releases/latest" -Headers @{ "User-Agent"="Trabajodor-USB"; "Accept"="application/vnd.github+json" }
  $QemuAsset = $QemuRelease.assets | Where-Object { $_.name -match "^QEMU-[0-9.]+-[0-9]+-anylinux-x86_64\.AppImage$" } | Select-Object -First 1
  if (-not $QemuAsset -or $QemuAsset.digest -notmatch "^sha256:") { Fail "No se encontró el paquete QEMU x86_64 esperado con digest." }
  $QemuDir = Join-Path $Tools "qemu"
  $QemuApp = Join-Path $QemuDir "QEMU-x86_64.AppImage"
  Download-Verified $QemuAsset.browser_download_url $QemuApp "SHA256" ($QemuAsset.digest -replace "^sha256:","")
  Save-Text (Join-Path $Cache "qemu.meta") "$($QemuRelease.tag_name)|$($QemuAsset.name)|$($QemuAsset.digest -replace '^sha256:','')"

  # Debian DVD-1, instalación offline; validar contra SHA512SUMS oficial.
  Write-Host ""
  Write-Host "[5/5] Descargando Debian para el ordenador virtual..."
  $DebianBase = "https://cdimage.debian.org/debian-cd/current/amd64/iso-dvd"
  $Listing = (Invoke-WebRequest -Uri "$DebianBase/" -Headers @{ "User-Agent"="Trabajodor-USB" }).Content
  $IsoMatches = [regex]::Matches($Listing, "debian-[0-9.]+-amd64-DVD-1\.iso") | ForEach-Object { $_.Value } | Select-Object -Unique
  $IsoName = $IsoMatches | Sort-Object -Descending | Select-Object -First 1
  if (-not $IsoName) { Fail "No se pudo identificar la ISO DVD-1 de Debian." }
  $Sums512 = (Invoke-WebRequest -Uri "$DebianBase/SHA512SUMS" -Headers @{ "User-Agent"="Trabajodor-USB" }).Content
  $IsoPattern = '^\s*([a-fA-F0-9]{128})\s+\*?' + [regex]::Escape($IsoName) + '\s*$'
  $IsoLine = $Sums512 -split "\r?\n" | Where-Object { $_ -match $IsoPattern } | Select-Object -First 1
  if (-not $IsoLine) { Fail "La ISO Debian no figura en SHA512SUMS." }
  $IsoSha = (($IsoLine.Trim() -split "\s+")[0]).ToLowerInvariant()
  $IsoPath = Join-Path $VmData "debian-install.iso"
  if (-not (Test-Path $IsoPath) -or (Get-FileHash -LiteralPath $IsoPath -Algorithm SHA512).Hash.ToLowerInvariant() -ne $IsoSha) {
    Download-Verified "$DebianBase/$IsoName" $IsoPath "SHA512" $IsoSha
  } else { Write-Host "Debian DVD-1 ya está descargado y verificado." -ForegroundColor Green }
  Save-Text (Join-Path $Cache "debian-iso.meta") "$IsoName|$IsoSha"

  Write-Host ""
  Write-Host "PREPARACIÓN WINDOWS COMPLETADA" -ForegroundColor Green
  Write-Host "USB: $Root"
  Write-Host "Node.js LTS: $Version (Linux portable cacheada)"
  Write-Host "Qwen3 4B Q4_K_M: verificado"
  Write-Host "QEMU: AppImage comunitaria verificada"
  Write-Host "Debian DVD-1: verificado"
  Write-Host "En EducaAndOS ejecuta: bash PREPARAR_EDUCAANDOS.sh y luego bash INICIAR_EDUCAANDOS.sh"
  Write-Host "Ollama no es necesario; no se instala nada globalmente."
}
finally {
  Remove-Item $Temp -Recurse -Force -ErrorAction SilentlyContinue
}

  $WinPattern = '^\s*([a-fA-F0-9]{64})\s+\*?' + [regex]::Escape($NodeWin) + '\s*$'
  $WinLine = $Sums.Content -split "\r?\n" | Where-Object { $_ -match $WinPattern } | Select-Object -First 1
  $LinuxPattern = '^\s*([a-fA-F0-9]{64})\s+\*?' + [regex]::Escape($NodeLinux) + '\s*$'
  $LinuxLine = $Sums.Content -split "\r?\n" | Where-Object { $_ -match $LinuxPattern } | Select-Object -First 1
  if (-not $WinLine -or -not $LinuxLine) { Fail "No se encontraron las sumas oficiales de Node.js." }
  $WinHash = (($WinLine.Trim() -split "\s+")[0]).ToLowerInvariant()
  $LinuxHash = (($LinuxLine.Trim() -split "\s+")[0]).ToLowerInvariant()

  $NodeZip = Join-Path $Temp $NodeWin
  New-Item -ItemType Directory -Force -Path $Temp | Out-Null
  Download-Verified "$NodeBase/$NodeWin" $NodeZip "SHA256" $WinHash
  $ExtractWin = Join-Path $Temp "node-win"
  Expand-Archive -LiteralPath $NodeZip -DestinationPath $ExtractWin -Force
  $NodeFolder = Join-Path $ExtractWin "node-$Version-win-x64"
  $NodeExe = Join-Path $NodeFolder "node.exe"
  $NpmCli = Join-Path $NodeFolder "node_modules\npm\bin\npm-cli.js"
  if (-not (Test-Path $NodeExe) -or -not (Test-Path $NpmCli)) { Fail "El paquete temporal de Node.js no contiene npm." }

  $env:npm_config_cache = Join-Path $Tools "npm-cache"
  & $NodeExe $NpmCli install --prefix $Root --omit=dev --no-audit --no-fund --no-progress
  if ($LASTEXITCODE -ne 0) { Fail "No se pudieron instalar las dependencias de Trabajodor en la USB." }

  # El binario Linux se conserva en caché y se extrae durante la preparación Linux.
  $NodeCache = Join-Path $Cache "node-linux.tar.xz"
  Download-Verified "$NodeBase/$NodeLinux" $NodeCache "SHA256" $LinuxHash
  Save-Text (Join-Path $Cache "node-linux.meta") "$Version|$NodeLinux|$LinuxHash"

  # llama.cpp CPU x64: elegir un release publicado que incluya el binario Linux y el digest verificable.
  Write-Host ""
  Write-Host "[2/5] Preparando el motor de IA portable..."
  $Releases = Invoke-RestMethod -Uri "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=30" -Headers @{ "User-Agent"="Trabajodor-USB"; "Accept"="application/vnd.github+json" }
  $Selected = $null
  foreach ($Item in $Releases) {
    $Asset = $Item.assets | Where-Object { $_.name -match "^llama-b[0-9]+-bin-ubuntu-x64\.tar\.gz$" -and $_.digest -match "^sha256:" } | Select-Object -First 1
    if ($Asset) { $Selected = [pscustomobject]@{ Tag=$Item.tag_name; Asset=$Asset }; break }
  }
  if (-not $Selected) { Fail "No se encontró una versión de llama.cpp con archivo Linux x64 y SHA-256 publicado." }
  $LlamaCache = Join-Path $Cache "llama-linux.tar.gz"
  Download-Verified $Selected.Asset.browser_download_url $LlamaCache "SHA256" ($Selected.Asset.digest -replace "^sha256:","")
  Save-Text (Join-Path $Cache "llama-linux.meta") "$($Selected.Tag)|$($Selected.Asset.name)|$($Selected.Asset.digest -replace '^sha256:','')"

  # Modelo Qwen3 4B Q4_K_M: solo CPU, sin instalar Ollama.
  Write-Host ""
  Write-Host "[3/5] Descargando el modelo Qwen3 4B..."
  $Model = Join-Path $Models "Qwen3-4B-Q4_K_M.gguf"
  $ModelSha = "7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5"
  if (-not (Test-Path $Model) -or (Get-FileHash -LiteralPath $Model -Algorithm SHA256).Hash.ToLowerInvariant() -ne $ModelSha) {
    Download-Verified "https://huggingface.co/Qwen/Qwen3-4B-GGUF/resolve/main/Qwen3-4B-Q4_K_M.gguf" $Model "SHA256" $ModelSha
  } else { Write-Host "Qwen3 ya está descargado y verificado." -ForegroundColor Green }

  # QEMU-AppImage comunitaria: el runtime no requiere FUSE según el README del empaquetador.
  Write-Host ""
  Write-Host "[4/5] Preparando QEMU portable..."
  $QemuRelease = Invoke-RestMethod -Uri "https://api.github.com/repos/pkgforge-dev/QEMU-AppImage/releases/latest" -Headers @{ "User-Agent"="Trabajodor-USB"; "Accept"="application/vnd.github+json" }
  $QemuAsset = $QemuRelease.assets | Where-Object { $_.name -match "^QEMU-[0-9.]+-[0-9]+-anylinux-x86_64\.AppImage$" } | Select-Object -First 1
  if (-not $QemuAsset -or $QemuAsset.digest -notmatch "^sha256:") { Fail "No se encontró el paquete QEMU x86_64 esperado con digest." }
  $QemuDir = Join-Path $Tools "qemu"
  $QemuApp = Join-Path $QemuDir "QEMU-x86_64.AppImage"
  Download-Verified $QemuAsset.browser_download_url $QemuApp "SHA256" ($QemuAsset.digest -replace "^sha256:","")
  Save-Text (Join-Path $Cache "qemu.meta") "$($QemuRelease.tag_name)|$($QemuAsset.name)|$($QemuAsset.digest -replace '^sha256:','')"

  # Debian DVD-1, instalación offline; validar contra SHA512SUMS oficial.
  Write-Host ""
  Write-Host "[5/5] Descargando Debian para el ordenador virtual..."
  $DebianBase = "https://cdimage.debian.org/debian-cd/current/amd64/iso-dvd"
  $Listing = (Invoke-WebRequest -Uri "$DebianBase/" -Headers @{ "User-Agent"="Trabajodor-USB" }).Content
  $IsoMatches = [regex]::Matches($Listing, "debian-[0-9.]+-amd64-DVD-1\.iso") | ForEach-Object { $_.Value } | Select-Object -Unique
  $IsoName = $IsoMatches | Sort-Object -Descending | Select-Object -First 1
  if (-not $IsoName) { Fail "No se pudo identificar la ISO DVD-1 de Debian." }
  $Sums512 = (Invoke-WebRequest -Uri "$DebianBase/SHA512SUMS" -Headers @{ "User-Agent"="Trabajodor-USB" }).Content
  $IsoPattern = '^\s*([a-fA-F0-9]{128})\s+\*?' + [regex]::Escape($IsoName) + '\s*$'
  $IsoLine = $Sums512 -split "\r?\n" | Where-Object { $_ -match $IsoPattern } | Select-Object -First 1
  if (-not $IsoLine) { Fail "La ISO Debian no figura en SHA512SUMS." }
  $IsoSha = (($IsoLine.Trim() -split "\s+")[0]).ToLowerInvariant()
  $IsoPath = Join-Path $VmData "debian-install.iso"
  if (-not (Test-Path $IsoPath) -or (Get-FileHash -LiteralPath $IsoPath -Algorithm SHA512).Hash.ToLowerInvariant() -ne $IsoSha) {
    Download-Verified "$DebianBase/$IsoName" $IsoPath "SHA512" $IsoSha
  } else { Write-Host "Debian DVD-1 ya está descargado y verificado." -ForegroundColor Green }
  Save-Text (Join-Path $Cache "debian-iso.meta") "$IsoName|$IsoSha"

  Write-Host ""
  Write-Host "PREPARACIÓN WINDOWS COMPLETADA" -ForegroundColor Green
  Write-Host "USB: $Root"
  Write-Host "Node.js LTS: $Version (Linux portable cacheada)"
  Write-Host "Qwen3 4B Q4_K_M: verificado"
  Write-Host "QEMU: AppImage comunitaria verificada"
  Write-Host "Debian DVD-1: verificado"
  Write-Host "En EducaAndOS ejecuta: bash PREPARAR_EDUCAANDOS.sh y luego bash INICIAR_EDUCAANDOS.sh"
  Write-Host "Ollama no es necesario; no se instala nada globalmente."
}
finally {
  Remove-Item $Temp -Recurse -Force -ErrorAction SilentlyContinue
}
