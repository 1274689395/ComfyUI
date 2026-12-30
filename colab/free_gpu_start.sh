#!/usr/bin/env bash
# 在免费 GPU 笔记本（Google Colab / Kaggle / Lightning）里起一个可公网访问的 ComfyUI。
# 用法: bash colab/free_gpu_start.sh
# 可选环境变量: SKIP_MODEL=1 跳过模型下载，COMFY_PORT=8188，WEB_PORT=8000
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

COMFY_PORT="${COMFY_PORT:-8188}"
WEB_PORT="${WEB_PORT:-8000}"
MODEL_FILE="ltx-video-2b-v0.9.5.safetensors"
MODEL_URLS=(
  "https://huggingface.co/Comfy-Org/LTX-Video_ComfyUI_repackaged/resolve/main/split_files/checkpoints/${MODEL_FILE}"
  "https://huggingface.co/Lightricks/LTX-Video/resolve/main/${MODEL_FILE}"
)

if ! nvidia-smi -L >/dev/null 2>&1; then
  echo "没有检测到 GPU。免费额度用完后 Colab 会回落到 CPU，跑视频不现实。"
  echo "请到「代码执行程序 → 更改运行时类型」选 T4 GPU 后重跑本格。"
  exit 1
fi
nvidia-smi --query-gpu=name,memory.total --format=csv,noheader

# 笔记本镜像自带与 CUDA 匹配的 torch，这里不能再让 pip 覆盖它
grep -v -E '^(torch|torchvision|torchaudio)([<>=].*)?$' requirements.txt > /tmp/req-no-torch.txt
python -m pip install -q -r /tmp/req-no-torch.txt || exit 1

mkdir -p models/checkpoints output
if [ "${SKIP_MODEL:-0}" != "1" ] && [ ! -f "models/checkpoints/$MODEL_FILE" ]; then
  for url in "${MODEL_URLS[@]}"; do
    echo "下载 $url"
    if curl -fL --retry 2 -o "models/checkpoints/$MODEL_FILE.part" "$url"; then
      mv "models/checkpoints/$MODEL_FILE.part" "models/checkpoints/$MODEL_FILE"
      break
    fi
  done
  rm -f "models/checkpoints/$MODEL_FILE.part"
  if [ ! -f "models/checkpoints/$MODEL_FILE" ]; then
    echo "模型没下下来。手动下载 LTX-Video 2B 单文件 checkpoint，"
    echo "命名为 $MODEL_FILE 放进 models/checkpoints/ 后重跑本格（或设 SKIP_MODEL=1）。"
    exit 1
  fi
fi

# 免费机器没有公网入口，用 cloudflared 快速隧道换一个 https 地址（页面必须是 https 才能调）
if [ ! -x /usr/local/bin/cloudflared ]; then
  curl -fL -o /usr/local/bin/cloudflared \
    https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64 || exit 1
  chmod +x /usr/local/bin/cloudflared
fi

setsid nohup python main.py --listen 127.0.0.1 --port "$COMFY_PORT" --enable-cors-header > comfy.log 2>&1 &
setsid nohup python -m http.server "$WEB_PORT" -d web > /dev/null 2>&1 &
setsid nohup cloudflared tunnel --no-autoupdate --url "http://127.0.0.1:$COMFY_PORT" > tunnel-api.log 2>&1 &
setsid nohup cloudflared tunnel --no-autoupdate --url "http://127.0.0.1:$WEB_PORT" > tunnel-web.log 2>&1 &

wait_for_url() {
  local i url
  for i in $(seq 1 45); do
    url="$(grep -Eo 'https://[a-z0-9-]+\.trycloudflare\.com' "$1" | head -1)"
    if [ -n "$url" ]; then
      echo "$url"
      return 0
    fi
    sleep 2
  done
  return 1
}

API_URL="$(wait_for_url tunnel-api.log)"
if [ -z "$API_URL" ]; then
  echo "隧道没起来，看 $ROOT/tunnel-api.log"
  exit 1
fi
WEB_URL="$(wait_for_url tunnel-web.log)"

cat <<EOF

后端地址（填进页面顶部输入框）：
  $API_URL
页面（用 GitHub Pages 的话忽略这个）：
  ${WEB_URL:-未启动}

T4 只有 16GB 显存，先小参数试：768×512、49 帧、20 步。
换模型文件名要同步改 web/workflows/ltxv_t2v.json 或页面里的「模型文件」。
日志：$ROOT/comfy.log
EOF
