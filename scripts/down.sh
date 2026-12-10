#!/usr/bin/env bash
# Borra el cluster kind (y con el todo lo instalado).
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
need kind
kind delete cluster --name "$CLUSTER_NAME"
