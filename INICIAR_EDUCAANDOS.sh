#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
NODE="$ROOT/tools/node/node"
URL="http://127.0.0.1:4179"
LOG="$ROOT/data/trabajodor-local.log"

fail() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }
[[ -x "$NODE" ]] || fail "No está preparado Node.js portable. Ejecuta primero bash PREPARAR_EDUCAANDOS.sh."
[[ -d "$ROOT/node_modules/ws" ]] || fail "Faltan dependencias. Ejecuta bash PREPARAR_EDUCAANDOS.sh."
[[ -d "$ROOT/node_modules/@novnc/novnc" ]] || fail "Falta noVNC. Ejecuta bash PREPARAR_EDUCAANDOS.sh."

mkdir -p "$ROOT/data" "$ROOT/data/tmp" "$ROOT/data/cache"
# Direct app/QEMU temporary and cache files to the USB instead of the classroom PC.
export TMPDIR="$ROOT/data/tmp"
export XDG_CACHE_HOME="$ROOT/data/cache"
if [[ -f "$LOG" && "$(stat -c %s "$LOG" 2>/dev/null || echo 0)" -gt 2097152 ]]; then
  mv -f "$LOG" "$LOG.1"
fi
export PATH="$ROOT/tools/node:$PATH"
export TRABAJODOR_VM_RAM_MB="${TRABAJODOR_VM_RAM_MB:-3072}"
export TRABAJODOR_VM_CPUS="${TRABAJODOR_VM_CPUS:-2}"

if [[ -x "$ROOT/tools/qemu/qemu-system-x86_64" && -x "$ROOT/tools/qemu/qemu-img" ]]; then
  export TRABAJODOR_QEMU_BIN="$ROOT/tools/qemu/qemu-system-x86_64"
  export TRABAJODOR_QEMU_IMG="$ROOT/tools/qemu/qemu-img"
fi

"$NODE" --version >/dev/null 2>&1 || fail "Node.js portable no puede ejecutarse en este equipo."

# Rechaza unidades USB montadas con noexec: no se intenta eludir la política del centro.
if command -v findmnt >/dev/null 2>&1; then
  OPTIONS="$(findmnt -no OPTIONS --target "$ROOT" 2>/dev/null || true)"
  case ",$OPTIONS," in
    *,noexec,*) fail "La memoria USB está montada con noexec. El sistema del centro bloquea la ejecución desde USB; no se intenta saltar esa restricción." ;;
  esac
fi

if command -v curl >/dev/null 2>&1; then
  curl -fsS "$URL/api/health" >/dev/null 2>&1 && fail "Trabajodor ya está abierto en $URL."
fi

printf 'Iniciando Trabajodor desde la memoria USB…\n'
printf 'La aplicación solo acepta conexiones de este equipo (127.0.0.1).\n'
printf 'Cierra esta ventana para detener el servicio y apagar la VM con seguridad.\n\n'

"$NODE" "$ROOT/src/local-runtime/server.js" >>"$LOG" 2>&1 &
SERVER_PID=$!

cleanup() {
  printf '\nCerrando Trabajodor…\n'
  kill -TERM "$SERVER_PID" 2>/dev/null || true
  wait "$SERVER_PID" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

READY=0
for _ in $(seq 1 60); do
  if curl -fsS "$URL/api/health" >/dev/null 2>&1; then READY=1; break; fi
  if ! kill -0 "$SERVER_PID" 2>/dev/null; then break; fi
  sleep 0.25
done
[[ "$READY" == "1" ]] || {
  tail -n 40 "$LOG" 2>/dev/null || true
  fail "Trabajodor no pudo iniciar. Consulta data/trabajodor-local.log."
}

if command -v xdg-open >/dev/null 2>&1; then
  xdg-open "$URL" >/dev/null 2>&1 &
fi
printf 'Trabajodor está listo: %s\n' "$URL"
printf 'IA portable: Qwen3 4B se inicia automáticamente al usar el asistente.\n'
wait "$SERVER_PID"
