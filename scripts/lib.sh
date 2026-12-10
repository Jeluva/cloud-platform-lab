#!/usr/bin/env bash
# Funciones comunes de up.sh, down.sh y smoke.sh
set -euo pipefail

CLUSTER_NAME="${CLUSTER_NAME:-platform-lab}"
KCTX="kind-${CLUSTER_NAME}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# En Windows, kind/helm/kubectl pueden estar fuera del PATH de Git Bash
for d in "$HOME/AppData/Local/Microsoft/WinGet/Links" "/c/Program Files/Docker/Docker/resources/bin"; do
  [ -d "$d" ] && PATH="$PATH:$d"
done
export PATH

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m PASS\033[0m %s\n' "$*"; }
bad()  { printf '\033[1;31m FAIL\033[0m %s\n' "$*"; }
need() { command -v "$1" >/dev/null 2>&1 || { echo "Falta '$1' en el PATH" >&2; exit 1; }; }
k()    { kubectl --context "$KCTX" "$@"; }
h()    { helm --kube-context "$KCTX" "$@"; }
skip() { [ "${1:-0}" = "1" ]; }

# Reintenta un comando hasta que devuelva 0 (uso: retry SEGUNDOS comando args...)
retry() {
  local secs="$1"; shift
  local end=$((SECONDS + secs))
  until "$@"; do
    [ "$SECONDS" -ge "$end" ] && return 1
    sleep 5
  done
}
