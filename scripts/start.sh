#!/usr/bin/env bash
# 启动 ComfyUI（Linux + NVIDIA GPU）
# 用法: bash scripts/start.sh [额外的 main.py 参数]
# 对外网访问: LISTEN=0.0.0.0 bash scripts/start.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [ ! -d ".venv" ]; then
  echo "未找到 .venv，请先运行: bash scripts/bootstrap.sh" >&2
  exit 1
fi
# shellcheck disable=SC1091
source .venv/bin/activate

ARGS=(--listen "${LISTEN:-127.0.0.1}" --port "${COMFY_PORT:-8188}" --enable-cors-header "${CORS_ORIGIN:-*}")
if [ -f "$ROOT/config/extra_model_paths.yaml" ]; then
  ARGS+=(--extra-model-paths-config "$ROOT/config/extra_model_paths.yaml")
fi

exec python main.py "${ARGS[@]}" "$@"
