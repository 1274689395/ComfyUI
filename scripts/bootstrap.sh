#!/usr/bin/env bash
# ComfyUI 环境初始化脚本（Linux + NVIDIA GPU）
# 用法: bash scripts/bootstrap.sh
# 可选环境变量: PYTHON=python3.12  CUDA_INDEX=https://download.pytorch.org/whl/cu128
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PY="${PYTHON:-python3}"
CUDA_INDEX="${CUDA_INDEX:-https://download.pytorch.org/whl/cu128}"
VENV="$ROOT/.venv"

"$PY" - <<'PY'
import sys
if sys.version_info < (3, 10):
    sys.exit("需要 Python >= 3.10，当前为 %s" % sys.version.split()[0])
PY

if [ ! -d "$VENV" ]; then
  echo "==> 创建虚拟环境 $VENV"
  "$PY" -m venv "$VENV"
fi
# shellcheck disable=SC1091
source "$VENV/bin/activate"
python -m pip install -U pip wheel

echo "==> 安装 PyTorch (CUDA 12.8)"
pip install torch torchvision torchaudio --index-url "$CUDA_INDEX"

echo "==> 安装 ComfyUI 依赖"
pip install -r requirements.txt

echo "==> 安装视频相关 custom nodes"
while IFS='|' read -r name url; do
  [ -z "${name:-}" ] && continue
  case "$name" in \#*) continue ;; esac
  target="custom_nodes/$name"
  if [ -d "$target/.git" ]; then
    echo "    已存在，跳过: $name"
  else
    echo "    clone: $name"
    git clone --depth 1 "$url" "$target"
  fi
  if [ -f "$target/requirements.txt" ]; then
    pip install -r "$target/requirements.txt"
  fi
done < scripts/custom_nodes.txt

echo "==> 完成。模型放置目录："
echo "    视频主模型   models/diffusion_models/"
echo "    文本编码器   models/text_encoders/"
echo "    VAE          models/vae/"
echo "    LoRA         models/loras/"
echo "    加速/放大    models/upscale_models/"
echo "    启动: bash scripts/start.sh"
