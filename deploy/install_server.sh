#!/usr/bin/env bash
# ติดตั้ง/อัปเดต Rnai Scholar บน Home Server (Ubuntu) — รันบนเครื่องเซิร์ฟเวอร์
# ใช้: bash deploy/install_server.sh        (เรียกอัตโนมัติจาก push_to_homeserver.sh)
set -euo pipefail

APP_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_USER="$(id -un)"
PORT="${RNAI_PORT:-8767}"
BASE_MODEL="qwen3:8b"
MODEL_NAME="rnai-scholar-v1"
SERVICE=/etc/systemd/system/rnai-scholar.service
FUNNEL_PATH="${RNAI_FUNNEL_PATH:-/scholar}"   # ลิงก์สาธารณะ: https://<เครื่อง>.ts.net/scholar

say() { printf '\n\033[1;32m▶ %s\033[0m\n' "$*"; }

say "1/5 แพ็กเกจระบบ (python3-venv, curl)"
if ! dpkg -s python3-venv >/dev/null 2>&1 || ! command -v curl >/dev/null; then
  sudo apt-get update -y
  sudo apt-get install -y python3-venv python3-pip curl
fi

say "2/5 Ollama"
if ! command -v ollama >/dev/null; then
  curl -fsSL https://ollama.com/install.sh | sh
fi
# ให้ Ollama ถอยให้เกม (รันบน VM เดียวกัน) และคืน RAM เมื่อไม่มีคนใช้ 30 นาที
sudo mkdir -p /etc/systemd/system/ollama.service.d
sudo tee /etc/systemd/system/ollama.service.d/rnai-priority.conf >/dev/null <<'CONF'
[Service]
Nice=10
CPUWeight=20
Environment=OLLAMA_KEEP_ALIVE=30m
CONF
sudo systemctl daemon-reload
sudo systemctl enable --now ollama
sudo systemctl restart ollama
for i in $(seq 1 20); do curl -sf http://127.0.0.1:11434/api/tags >/dev/null && break; sleep 1; done

say "3/5 โมเดล $MODEL_NAME (จาก $BASE_MODEL ~5 GB ดาวน์โหลดครั้งแรกเท่านั้น)"
ollama list | grep -q "^$BASE_MODEL" || ollama pull "$BASE_MODEL"
ollama create "$MODEL_NAME" -f "$APP_DIR/Modelfile.scholar-v1"

say "4/5 Python virtualenv + แพ็กเกจ"
cd "$APP_DIR"
[ -d .venv ] || python3 -m venv .venv
.venv/bin/pip install -q --upgrade pip
.venv/bin/pip install -q -e .
[ -f requirements.txt ] && .venv/bin/pip install -q -r requirements.txt

say "5/5 รหัสเข้าใช้ + systemd service"
ENV_FILE="$APP_DIR/.env"
if [ ! -f "$ENV_FILE" ]; then
  CODE="stou-$(python3 -c 'import secrets;print(secrets.token_hex(3))')"
  cat > "$ENV_FILE" <<ENVEOF
RNAI_ACCESS_CODE=$CODE
RNAI_CHAT_PER_MIN=8
# โหมด Hybrid 3 ชั้น: Gemini ตัวหลัก → Groq สำรอง Cloud → Ollama สำรองออฟไลน์
RNAI_PROVIDER=auto
# GEMINI_API_KEY=ใส่คีย์จาก-Google-AI-Studio-ที่นี่
# GEMINI_MODEL=gemini-3.5-flash-lite
# GROQ_API_KEY=ใส่คีย์จาก-Groq-Console-ที่นี่
# GROQ_MODEL=openai/gpt-oss-120b
ENVEOF
  chmod 600 "$ENV_FILE"
  echo "   สร้างรหัสเข้าใช้ใหม่แล้ว (แก้ได้ที่ $ENV_FILE)"
fi
sudo tee "$SERVICE" >/dev/null <<UNIT
[Unit]
Description=Rnai Scholar (STOU research assistant)
After=network-online.target ollama.service
Wants=network-online.target ollama.service

[Service]
User=$APP_USER
WorkingDirectory=$APP_DIR
ExecStart=$APP_DIR/.venv/bin/python -m rnai_cli.scholar_main --host 0.0.0.0 --port $PORT --no-browser
Restart=always
RestartSec=3
Environment=PYTHONUNBUFFERED=1
EnvironmentFile=-$APP_DIR/.env

[Install]
WantedBy=multi-user.target
UNIT
sudo systemctl daemon-reload
sudo systemctl enable rnai-scholar >/dev/null
sudo systemctl restart rnai-scholar

# ไฟร์วอลล์: เปิดเฉพาะวงแลนบ้าน
if command -v ufw >/dev/null && sudo ufw status | grep -q "Status: active"; then
  sudo ufw allow from 192.168.1.0/24 to any port "$PORT" proto tcp >/dev/null
fi

# Tailscale Funnel: เพิ่มเฉพาะเส้นทาง /scholar — ไม่แตะ "/" ของเกม
PUBLIC_URL=""
if command -v tailscale >/dev/null && tailscale status >/dev/null 2>&1; then
  sudo tailscale funnel --bg --set-path="$FUNNEL_PATH" "http://127.0.0.1:$PORT" >/dev/null
  HOST="$(tailscale status --json | python3 -c 'import sys,json;print(json.load(sys.stdin)["Self"]["DNSName"].rstrip("."))')"
  PUBLIC_URL="https://$HOST$FUNNEL_PATH/"
fi

sleep 3
IP="$(hostname -I | awk '{print $1}')"
if curl -sf "http://127.0.0.1:$PORT/api/scholar/status" >/dev/null; then
  say "เสร็จแล้ว ✅  เปิดใช้งานที่ http://$IP:$PORT"
  echo "   ทำเนียบ: http://$IP:$PORT/catalog   คู่มือ: http://$IP:$PORT/guide"
  [ -n "$PUBLIC_URL" ] && echo "   🌐 สาธารณะ: $PUBLIC_URL"
  grep -h '^RNAI_ACCESS_CODE=' "$ENV_FILE" | sed 's/^RNAI_ACCESS_CODE=/   🔑 รหัสเข้าใช้: /'
  echo "   ตรวจว่าเกมยังอยู่ครบ:"; sudo tailscale funnel status 2>/dev/null | sed 's/^/     /'
else
  echo "⚠️  เซิร์ฟเวอร์ยังไม่ตอบ ดู log: journalctl -u rnai-scholar -n 50 --no-pager"
  exit 1
fi
