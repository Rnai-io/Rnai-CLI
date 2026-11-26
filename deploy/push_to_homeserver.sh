#!/usr/bin/env bash
# ส่งโค้ดจาก Mac ขึ้น Home Server แล้วติดตั้ง/รีสตาร์ตให้อัตโนมัติ — รันบน Mac
# ใช้: bash deploy/push_to_homeserver.sh            (ค่าเริ่มต้น rnai@192.168.1.221)
#      bash deploy/push_to_homeserver.sh user@host
set -euo pipefail
TARGET="${1:-rnai@192.168.1.221}"
REMOTE_DIR="${REMOTE_DIR:-~/rnai-cli}"
SRC="$(cd "$(dirname "$0")/.." && pwd)"

echo "▶ ส่งไฟล์ $SRC → $TARGET:$REMOTE_DIR"
rsync -az --delete \
  --exclude '.git/' --exclude '.venv/' --exclude '.env' --exclude '__pycache__/' --exclude '*.egg-info/' \
  --exclude 'rnai_mobile/' --exclude 'public/' --exclude '.rnai/' \
  --exclude '*.gguf' --exclude '*.pdf' --exclude 'Claude outputs/' \
  "$SRC/" "$TARGET:$REMOTE_DIR/"

echo "▶ ติดตั้ง/รีสตาร์ตบนเซิร์ฟเวอร์ (อาจถามรหัส sudo)"
ssh -t "$TARGET" "bash $REMOTE_DIR/deploy/install_server.sh"
