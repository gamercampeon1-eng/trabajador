$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Tools = Join-Path $Root "tools"
$Target = Join-Path $Tools "node"
$Node = Join-Path $Target "node.exe"

if (Test-Path $Node) {
  $Version = (& $Node --version).Trim()
  if ($Version -match "^v(\d+)\." -and [int]$Matches[1] -ge 20 -and (Test-Path (Join-Path $Target "npm.cmd"))) {
    Write-Host "Node portable ya está preparado: $Version" -ForegroundColor Green
    exit 0
  }
}

New-Item -ItemType Directory -Force -Path $Tools | Out-Null
Write-Host "Buscando la última versión LTS de Node.js 24 para Windows x64..."
$Index = Invoke-RestMethod -Uri "https://nodejs.org/dist/index.json"
$Release = $Index | Where-Object { $_.version -match "^v24\." -and $_.lts } | Select-Object -First 1
if (-not $Release) { throw "No se pudo encontrar una versión LTS compatible de Node.js 24." }
$Version = $Release.version
$ZipName = "node-$Version-win-x64.zip"
$Base = "https://nodejs.org/dist/$Version"
$Zip = Join-Path $Tools $ZipName
$Sums = Join-Path $Tools "node-SHASUMS256.txt"
$Staging = Join-Path $Tools "node-staging"
$Extracted = Join-Path $Staging ("node-" + $Version + "-win-x64")
$NewTarget = Join-Path $Tools "node-new"
$OldTarget = Join-Path $Tools "node-old"

try {
  Write-Host "Descargando Node.js portable oficial ($Version)..."
  Invoke-WebRequest -Uri "$Base/$ZipName" -OutFile "$Zip.part" -UseBasicParsing
  Move-Item "$Zip.part" $Zip -Force
  Invoke-WebRequest -Uri "$Base/SHASUMS256.txt" -OutFile $Sums -UseBasicParsing

  $Escaped = [regex]::Escape($ZipName)
  $Line = Get-Content $Sums | Where-Object { $_ -match "^([a-fA-F0-9]{64})\s+\*?$Escaped$" } | Select-Object -First 1
  if (-not $Line) { throw "El archivo no aparece en SHASUMS256.txt." }
  $Expected = (($Line.Trim() -split "\s+")[0]).ToLowerInvariant()
  $Actual = (Get-FileHash -Path $Zip -Algorithm SHA256).Hash.ToLowerInvariant()
  if ($Expected -ne $Actual) { throw "La verificación SHA-256 de Node.js ha fallado." }

  Remove-Item $Staging,$NewTarget -Recurse -Force -ErrorAction SilentlyContinue
  Expand-Archive -Path $Zip -DestinationPath $Staging -Force
  if (-not (Test-Path (Join-Path $Extracted "node.exe")) -or -not (Test-Path (Join-Path $Extracted "npm.cmd"))) {
    throw "El paquete descargado no contiene node.exe y npm.cmd."
  }
  Copy-Item $Extracted $NewTarget -Recurse -Force
  Remove-Item $OldTarget -Recurse -Force -ErrorAction SilentlyContinue
  if (Test-Path $Target) { Move-Item $Target $OldTarget }
  Move-Item $NewTarget $Target
  Remove-Item $OldTarget -Recurse -Force -ErrorAction SilentlyContinue

  $Installed = (& $Node --version).Trim()
  if ($Installed -ne $Version) { throw "La comprobación de Node portable no coincide: $Installed." }
  Write-Host "Node.js portable preparado: $Installed" -ForegroundColor Green
}
catch {
  Remove-Item "$Zip.part" -Force -ErrorAction SilentlyContinue
  Remove-Item $NewTarget -Recurse -Force -ErrorAction SilentlyContinue
  throw
}
finally {
  Remove-Item $Staging -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item $Zip -Force -ErrorAction SilentlyContinue
  Remove-Item $Sums -Force -ErrorAction SilentlyContinue
}
