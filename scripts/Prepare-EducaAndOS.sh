#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
TOOLS="$ROOT/tools"
DATA="$ROOT/data"
MODEL_DIR="$DATA/models"
# Keep extraction and download scratch files on the USB, not the classroom PC's internal disk.
mkdir -p "$DATA"
TMP="$(mktemp -d "$DATA/.prepare-tmp.XXXXXX")"
mkdir -p "$TOOLS" "$MODEL_DIR"
cleanup() {
  rm -rf "$TMP"
  for partial in "${MODEL:-}.part" "${ISO_PATH:-}.part" "${QEMU_APP:-}.part"; do
    [[ "$partial" == ".part" ]] || rm -f "$partial"
  done
}
trap cleanup EXIT

fail() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || fail "Falta la herramienta del sistema: $1"; }
for tool in tar sha256sum sha512sum find mktemp cp chmod df awk; do need "$tool"; done

ARCH="$(uname -m)"
[[ "$ARCH" == "x86_64" ]] || fail "Esta preparación automática necesita EducaAndOS de 64 bits x86_64. Arquitectura detectada: $ARCH."
[[ -w "$ROOT" ]] || fail "No se puede escribir en la memoria USB. Comprueba que está montada con permisos de escritura."
# FAT32 limita archivos individuales a 4 GB; noexec es una política del sistema del aula.
if command -v findmnt >/dev/null 2>&1; then
  read -r FS_TYPE FS_OPTIONS < <(findmnt -n -o FSTYPE,OPTIONS --target "$ROOT" | awk '{print $1, $2}')
  case "$FS_TYPE" in
    vfat|fat|msdos) fail "USB FAT32 incompatible: usa exFAT, NTFS o ext4 para archivos de más de 4 GB." ;;
  esac
  case ",$FS_OPTIONS," in
    *,noexec,*) fail "La USB está montada con noexec. El centro bloquea la ejecución desde esta unidad; no se intentará eludirlo." ;;
  esac
fi

# Prueba real de permisos de ejecución antes de descargar herramientas grandes.
EXEC_PROBE="$TOOLS/.exec-check-$$.sh"
printf '#!/bin/sh\nexit 0\n' > "$EXEC_PROBE"
chmod u+x "$EXEC_PROBE" 2>/dev/null || true
if ! "$EXEC_PROBE" >/dev/null 2>&1; then
  rm -f "$EXEC_PROBE"
  fail "Este montaje USB no permite ejecutar programas. No se copiarán binarios a otras carpetas para esquivar la política del centro; usa una unidad o montaje autorizado con ejecución."
fi
rm -f "$EXEC_PROBE"

TMP_FREE_KB="$(df -Pk "$TMP" | awk 'NR==2 {print $4}')"
(( TMP_FREE_KB >= 500000 )) || fail "Necesitas al menos 500 MB libres en la USB para los archivos temporales de preparación."

FREE_KB="$(df -Pk "$ROOT" | awk 'NR==2 {print $4}')"
(( FREE_KB >= 12000000 )) || fail "Necesitas al menos 12 GB libres para preparar modelo, motor e ISO. La USB no tiene espacio suficiente."

printf '\n=== TRABAJODOR · PREPARACIÓN PORTABLE PARA EDUCAANDOS ===\n'
printf 'USB: %s\n' "$ROOT"
printf 'Espacio libre: %s GB\n' "$((FREE_KB / 1024 / 1024))"

# Node.js: extraer en el TMP Linux y copiar un único ejecutable a la USB.
CACHE="$TOOLS/cache"
mkdir -p "$CACHE"
NODE_DIR="$TOOLS/node"
NODE_EXE="$NODE_DIR/node"
NODE_ARCHIVE="$CACHE/node-linux.tar.xz"
NODE_META="$CACHE/node-linux.meta"
mkdir -p "$NODE_DIR"
if [[ ! -f "$NODE_ARCHIVE" || ! -f "$NODE_META" ]]; then
  need curl
  need python3
  need sed
  need tail
  printf '\nPreparando caché de Node.js desde nodejs.org...\n'
  curl -fsSL --retry 3 https://nodejs.org/dist/latest-v24.x/SHASUMS256.txt -o "$TMP/node-SHASUMS256.txt"
  NODE_FILE="$(awk '$2 ~ /^node-v24[.].*-linux-x64[.]tar[.]xz$/ {print $2}' "$TMP/node-SHASUMS256.txt" | tail -n1)"
  [[ -n "$NODE_FILE" ]] || fail "No se encontró el paquete Linux x64 de Node 24."
  NODE_VERSION="$(printf '%s' "$NODE_FILE" | sed 's/^node-//; s/-linux-x64.*$//')"
  EXPECTED="$(awk -v f="$NODE_FILE" '$2==f || $2=="*"f {print $1; exit}' "$TMP/node-SHASUMS256.txt")"
  [[ -n "$EXPECTED" ]] || fail "No aparece Node.js en SHASUMS256.txt."
  curl -fL --retry 3 "https://nodejs.org/dist/$NODE_VERSION/$NODE_FILE" -o "$NODE_ARCHIVE.part"
  ACTUAL="$(sha256sum "$NODE_ARCHIVE.part" | awk '{print $1}')"
  [[ "$ACTUAL" == "$EXPECTED" ]] || fail "No coincide el SHA-256 de Node.js."
  mv "$NODE_ARCHIVE.part" "$NODE_ARCHIVE"
  printf '%s|%s|%s\n' "$NODE_VERSION" "$NODE_FILE" "$EXPECTED" > "$NODE_META"
fi
IFS='|' read -r NODE_VERSION NODE_FILE NODE_SHA < "$NODE_META"
[[ -n "$NODE_VERSION" && -n "$NODE_FILE" && -n "$NODE_SHA" ]] || fail "La metadata de Node.js está dañada."
ACTUAL="$(sha256sum "$NODE_ARCHIVE" | awk '{print $1}')"
[[ "$ACTUAL" == "$NODE_SHA" ]] || fail "El SHA-256 del archivo Node.js cacheado no coincide."
rm -rf "$TMP/node"
mkdir -p "$TMP/node"
tar -xJf "$NODE_ARCHIVE" -C "$TMP/node"
NODE_EXTRACT="$TMP/node/node-$NODE_VERSION-linux-x64"
[[ -x "$NODE_EXTRACT/bin/node" && -f "$NODE_EXTRACT/lib/node_modules/npm/bin/npm-cli.js" ]] || fail "El paquete portable de Node/npm está incompleto."
if [[ ! -d "$ROOT/node_modules/ws" || ! -d "$ROOT/node_modules/@novnc/novnc" ]]; then
  printf '\nInstalando las dependencias JavaScript en la USB...\n'
  export npm_config_cache="$TOOLS/npm-cache"
  if ! "$NODE_EXTRACT/bin/node" "$NODE_EXTRACT/lib/node_modules/npm/bin/npm-cli.js" install --prefix "$ROOT" --offline --omit=dev --no-audit --no-fund --no-progress; then
    printf 'La caché npm no contiene todos los paquetes; probando el registro npm si hay Internet...\n'
    "$NODE_EXTRACT/bin/node" "$NODE_EXTRACT/lib/node_modules/npm/bin/npm-cli.js" install --prefix "$ROOT" --omit=dev --no-audit --no-fund --no-progress || fail "No se pudieron instalar ws y noVNC. Ejecuta PREPARAR_USB_WINDOWS.bat en tu PC con Internet."
  fi
fi
cp "$NODE_EXTRACT/bin/node" "$NODE_EXE"
chmod u+x "$NODE_EXE" 2>/dev/null || true
"$NODE_EXE" --version >/dev/null 2>&1 || fail "El binario Node.js no se puede ejecutar desde la USB."
export PATH="$NODE_DIR:$PATH"
# llama.cpp: binario CPU x64 cacheado y verificado por SHA-256.
LLAMA_DIR="$TOOLS/llama"
LLAMA_ARCHIVE="$CACHE/llama-linux.tar.gz"
LLAMA_META="$CACHE/llama-linux.meta"
LLAMA_BIN="$(find "$LLAMA_DIR" -type f -name llama-server -print -quit 2>/dev/null || true)"
if [[ -z "$LLAMA_BIN" ]]; then
  printf '\n[3/5] Preparando llama.cpp CPU x64...\n'
  if [[ ! -f "$LLAMA_ARCHIVE" || ! -f "$LLAMA_META" ]]; then
    need curl
    need python3
    python3 - "$TMP/llama-meta.txt" <<'PY'
import json, re, sys, urllib.request
req = urllib.request.Request(
    "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=30",
    headers={"Accept":"application/vnd.github+json","User-Agent":"Trabajodor-USB"},
)
with urllib.request.urlopen(req, timeout=30) as response:
    releases = json.load(response)
selected = None
for release in releases:
    asset = next((a for a in release.get("assets", [])
                  if re.fullmatch(r"llama-b[0-9]+-bin-ubuntu-x64\.tar\.gz", a.get("name", ""))), None)
    if asset and (asset.get("digest") or "").startswith("sha256:"):
        selected = (release.get("tag_name", ""), asset, asset["digest"].split(":", 1)[1])
        break
if not selected:
    raise SystemExit("No se encontró una release de llama.cpp con binario Ubuntu x64 y digest SHA-256.")
tag, asset, digest = selected
with open(sys.argv[1], "w", encoding="utf-8") as file:
    file.write(tag + "|" + asset["name"] + "|" + digest + "\n")
PY
    IFS='|' read -r LLAMA_TAG LLAMA_FILE LLAMA_SHA < "$TMP/llama-meta.txt"
    curl -fL --retry 3 "https://github.com/ggml-org/llama.cpp/releases/download/$LLAMA_TAG/$LLAMA_FILE" -o "$LLAMA_ARCHIVE.part"
    ACTUAL="$(sha256sum "$LLAMA_ARCHIVE.part" | awk '{print $1}')"
    [[ "$ACTUAL" == "$LLAMA_SHA" ]] || fail "El SHA-256 de llama.cpp no coincide con GitHub."
    mv "$LLAMA_ARCHIVE.part" "$LLAMA_ARCHIVE"
    printf '%s|%s|%s\n' "$LLAMA_TAG" "$LLAMA_FILE" "$LLAMA_SHA" > "$LLAMA_META"
  fi
  IFS='|' read -r LLAMA_TAG LLAMA_FILE LLAMA_SHA < "$LLAMA_META"
  [[ -n "$LLAMA_SHA" ]] || fail "La metadata de llama.cpp está dañada."
  ACTUAL="$(sha256sum "$LLAMA_ARCHIVE" | awk '{print $1}')"
  [[ "$ACTUAL" == "$LLAMA_SHA" ]] || fail "El SHA-256 del archivo llama.cpp cacheado no coincide."
  mkdir -p "$TMP/llama-extracted" "$LLAMA_DIR"
  tar -xzf "$LLAMA_ARCHIVE" -C "$TMP/llama-extracted"
  # Dereference symlinks on the temporary Linux filesystem before copying to exFAT/NTFS.
  cp -aL "$TMP/llama-extracted/." "$LLAMA_DIR/"
  LLAMA_BIN="$(find "$LLAMA_DIR" -type f -name llama-server -print -quit)"
  [[ -n "$LLAMA_BIN" ]] || fail "El paquete verificado no contiene llama-server."
  chmod u+x "$LLAMA_BIN" 2>/dev/null || true
  [[ -x "$LLAMA_BIN" ]] || fail "No se puede ejecutar llama-server desde esta USB."
else
  chmod u+x "$LLAMA_BIN" 2>/dev/null || true
  [[ -x "$LLAMA_BIN" ]] || fail "llama-server no se puede ejecutar desde esta USB."
  printf '\n[3/5] llama.cpp portable ya está preparado.\n'
fi

# Qwen3 4B Q4_K_M: archivo único de 2,5 GB, con SHA-256 publicado por el repositorio oficial Qwen.
MODEL="$MODEL_DIR/Qwen3-4B-Q4_K_M.gguf"
if [[ ! -f "$MODEL" ]] || [[ "$(sha256sum "$MODEL" | awk '{print $1}')" != "7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5" ]]; then
  need curl
  printf '\n[4/4] Descargando Qwen3 4B Q4_K_M (aprox. 2,5 GB) y verificando SHA-256...\n'
  rm -f "$MODEL.part"
  curl -fL --retry 5 --retry-delay 2 "https://huggingface.co/Qwen/Qwen3-4B-GGUF/resolve/main/Qwen3-4B-Q4_K_M.gguf" -o "$MODEL.part"
  ACTUAL="$(sha256sum "$MODEL.part" | awk '{print $1}')"
  [[ "$ACTUAL" == "7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5" ]] || fail "El SHA-256 del modelo Qwen3 no coincide. Se conserva el modelo anterior si existía."
  mv "$MODEL.part" "$MODEL"
else
  printf '\n[4/4] El modelo Qwen3 4B ya está verificado en la USB.\n'
fi

# QEMU-AppImage portable: runtime community build, integrity checked with GitHub SHA-256.
QEMU_DIR="$TOOLS/qemu"
QEMU_BIN="$QEMU_DIR/qemu-system-x86_64"
QEMU_IMG="$QEMU_DIR/qemu-img"
QEMU_APP="$QEMU_DIR/QEMU-x86_64.AppImage"
QEMU_META="$CACHE/qemu.meta"
mkdir -p "$QEMU_DIR"
if [[ ! -f "$QEMU_APP" || ! -f "$QEMU_META" ]]; then
  need curl
  need python3
  printf '\nPreparando QEMU-AppImage portable...\n'
  python3 - "$TMP/qemu-meta.txt" <<'PY'
import json, re, sys, urllib.request
req = urllib.request.Request(
    "https://api.github.com/repos/pkgforge-dev/QEMU-AppImage/releases/latest",
    headers={"Accept":"application/vnd.github+json","User-Agent":"Trabajodor-USB"},
)
with urllib.request.urlopen(req, timeout=30) as response:
    release = json.load(response)
assets = release.get("assets", [])
candidates = [a for a in assets if a.get("name","").lower().endswith(".appimage") and re.search(r"x86[_-]64|amd64", a.get("name",""), re.I) and (a.get("digest") or "").startswith("sha256:")]
if len(candidates) != 1:
    raise SystemExit("No se pudo identificar una AppImage QEMU x86_64 única con SHA-256.")
asset = candidates[0]
digest = asset["digest"].split(":", 1)[1]
with open(sys.argv[1], "w", encoding="utf-8") as file:
    file.write(release["tag_name"] + "|" + asset["name"] + "|" + asset["browser_download_url"] + "|" + digest + "\n")
PY
  IFS='|' read -r QEMU_TAG QEMU_FILE QEMU_URL QEMU_SHA < "$TMP/qemu-meta.txt"
  curl -fL --retry 3 "$QEMU_URL" -o "$QEMU_APP.part"
  ACTUAL="$(sha256sum "$QEMU_APP.part" | awk '{print $1}')"
  [[ "$ACTUAL" == "$QEMU_SHA" ]] || fail "El SHA-256 de QEMU-AppImage no coincide con GitHub."
  mv "$QEMU_APP.part" "$QEMU_APP"
  printf '%s|%s|%s\n' "$QEMU_TAG" "$QEMU_FILE" "$QEMU_SHA" > "$QEMU_META"
fi
IFS='|' read -r QEMU_TAG QEMU_FILE QEMU_SHA < "$QEMU_META"
[[ -n "$QEMU_SHA" ]] || fail "La metadata de QEMU está dañada."
ACTUAL="$(sha256sum "$QEMU_APP" | awk '{print $1}')"
[[ "$ACTUAL" == "$QEMU_SHA" ]] || fail "El SHA-256 de QEMU-AppImage no coincide."
chmod u+x "$QEMU_APP" 2>/dev/null || true
cat > "$QEMU_BIN" <<'EOF'
#!/bin/sh
DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)"
exec "$DIR/QEMU-x86_64.AppImage" qemu-system-x86_64 "$@"
EOF
cat > "$QEMU_IMG" <<'EOF'
#!/bin/sh
DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)"
exec "$DIR/QEMU-x86_64.AppImage" qemu-img "$@"
EOF
chmod u+x "$QEMU_BIN" "$QEMU_IMG" 2>/dev/null || true
[[ -x "$QEMU_BIN" && -x "$QEMU_IMG" ]] || fail "No se pueden ejecutar los lanzadores QEMU desde esta USB."
"$QEMU_BIN" --version >/dev/null 2>&1 || fail "QEMU portable no arranca. Revisa compatibilidad de AppImage en este EducaAndOS."
"$QEMU_IMG" --version >/dev/null 2>&1 || fail "qemu-img portable no arranca en este EducaAndOS."

"$LLAMA_BIN" --version >/dev/null 2>&1 || fail "El binario llama-server no arranca en este sistema. Revisa compatibilidad de CPU o bibliotecas."

# Debian DVD-1, descargado y verificado desde Windows o directamente desde el mirror oficial.
VM_DIR="$DATA/linux-vm"
mkdir -p "$VM_DIR"
ISO_PATH="$VM_DIR/debian-install.iso"
ISO_META="$CACHE/debian-iso.meta"
if [[ ! -f "$ISO_PATH" || ! -f "$ISO_META" ]]; then
  need curl
  need grep
  need sort
  need tail
  printf '\nPreparando la ISO DVD-1 de Debian...\n'
  DEBIAN_BASE="https://cdimage.debian.org/debian-cd/current/amd64/iso-dvd"
  ISO_NAME="$(curl -fsSL --retry 3 "$DEBIAN_BASE/" | grep -oE 'debian-[0-9.]+-amd64-DVD-1\.iso' | sort -Vu | tail -n1)"
  [[ -n "$ISO_NAME" ]] || fail "No se pudo identificar la ISO DVD-1 de Debian."
  curl -fsSL --retry 3 "$DEBIAN_BASE/SHA512SUMS" -o "$TMP/SHA512SUMS"
  EXPECTED="$(awk -v f="$ISO_NAME" '$2==f || $2=="*"f {print $1; exit}' "$TMP/SHA512SUMS")"
  [[ -n "$EXPECTED" ]] || fail "La ISO Debian no figura en SHA512SUMS."
  curl -fL --retry 5 --retry-delay 2 "$DEBIAN_BASE/$ISO_NAME" -o "$ISO_PATH.part"
  ACTUAL="$(sha512sum "$ISO_PATH.part" | awk '{print $1}')"
  [[ "$ACTUAL" == "$EXPECTED" ]] || fail "La suma SHA-512 de Debian no coincide."
  mv "$ISO_PATH.part" "$ISO_PATH"
  printf '%s|%s\n' "$ISO_NAME" "$EXPECTED" > "$ISO_META"
fi
IFS='|' read -r ISO_NAME ISO_SHA < "$ISO_META"
[[ -n "$ISO_NAME" && -n "$ISO_SHA" ]] || fail "La metadata de Debian está dañada."
ACTUAL="$(sha512sum "$ISO_PATH" | awk '{print $1}')"
[[ "$ACTUAL" == "$ISO_SHA" ]] || fail "La verificación SHA-512 de Debian ha fallado."
DISK_PATH="$VM_DIR/debian.qcow2"
if [[ ! -f "$DISK_PATH" ]]; then
  printf 'Creando disco qcow2 dinámico de 32 GB (no reserva 32 GB de entrada)...\n'
  "$QEMU_IMG" create -f qcow2 "$DISK_PATH" 32G
fi

printf '\nPREPARACIÓN COMPLETADA.\n'
printf 'IA portable: Qwen3 4B Q4_K_M (2,5 GB).\n'
printf 'No hace falta Ollama ni instalar programas globales.\n'
printf 'Inicia Trabajodor con: bash INICIAR_EDUCAANDOS.sh\n'
printf 'Los modelos y datos se quedan en la carpeta data/ de la memoria USB.\n'

rm -rf "$TMP"
