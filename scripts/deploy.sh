#!/usr/bin/env bash
# Deploy AuraMatch frontend ไปยัง server ผ่าน SSH (server ไม่ต้องออกอินเทอร์เน็ต)
#
#   scripts/deploy.sh <dev|uat|prod> <user@host>
#
# ขั้นตอน: build image จาก branch origin/<env> บนเครื่องนี้ -> ส่ง image ทาง ssh
#          -> รัน container บน server -> เช็ค /healthz
#
# ตัวแปรที่ override ได้:
#   API_URL   URL backend (default: Render)
#   WEB_PORT  port บน server (default: prod=80, uat=8082, dev=8081)
#   REF       git ref ที่จะ build (default: origin/<env>) เช่น REF=HEAD เพื่อ build working copy ที่ commit แล้ว
set -euo pipefail

ENV_NAME="${1:-}"
HOST="${2:-${DEPLOY_HOST:-}}"
case "$ENV_NAME" in
  prod) DEFAULT_PORT=80 ;;
  uat)  DEFAULT_PORT=8082 ;;
  dev)  DEFAULT_PORT=8081 ;;
  *) echo "usage: $0 <dev|uat|prod> <user@host>" >&2; exit 1 ;;
esac
[ -n "$HOST" ] || { echo "usage: $0 <dev|uat|prod> <user@host>" >&2; exit 1; }

API_URL="${API_URL:-https://auramatch-backend-sb6o.onrender.com}"
WEB_PORT="${WEB_PORT:-$DEFAULT_PORT}"
REF="${REF:-origin/$ENV_NAME}"
CONTAINER="auramatch-$ENV_NAME"

cd "$(git rev-parse --show-toplevel)"

# ใช้ ssh connection เดียวตลอดสคริปต์ -> ถามรหัสผ่านครั้งเดียว
SOCK="$(mktemp -u "${TMPDIR:-/tmp}/auramatch-ssh.XXXXXX")"
SSH=(ssh -o ControlMaster=auto -o ControlPath="$SOCK" -o ControlPersist=120)
trap '"${SSH[@]}" -O exit "$HOST" 2>/dev/null || true' EXIT

echo "==> เชื่อมต่อ $HOST"
ARCH="$("${SSH[@]}" "$HOST" uname -m)"
case "$ARCH" in
  x86_64)        PLATFORM=linux/amd64 ;;
  aarch64|arm64) PLATFORM=linux/arm64 ;;
  *) echo "ไม่รองรับสถาปัตยกรรม $ARCH" >&2; exit 1 ;;
esac

if [[ "$REF" == origin/* ]]; then
  echo "==> git fetch ${REF#origin/}"
  git fetch -q origin "${REF#origin/}"
fi
SHA="$(git rev-parse --short "$REF")"
IMAGE="auramatch-web:$ENV_NAME-$SHA"

echo "==> build $IMAGE ($PLATFORM) จาก $REF"
# build จาก git archive -> ได้โค้ดตาม commit นั้นตรง ๆ ไม่ปนไฟล์ที่ยังไม่ commit
git archive --format=tar "$REF" | docker build --platform "$PLATFORM" \
  --build-arg API_URL="$API_URL" -t "$IMAGE" -

echo "==> ส่ง image ขึ้น server"
docker save "$IMAGE" | gzip | "${SSH[@]}" "$HOST" 'gunzip | docker load'

echo "==> รัน $CONTAINER ที่ port $WEB_PORT"
"${SSH[@]}" "$HOST" bash -s -- "$CONTAINER" "$IMAGE" "$WEB_PORT" "$API_URL" <<'REMOTE'
set -euo pipefail
CONTAINER="$1" IMAGE="$2" WEB_PORT="$3" API_URL="$4"
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
docker run -d --name "$CONTAINER" --restart unless-stopped \
  -p "$WEB_PORT:80" -e API_URL="$API_URL" "$IMAGE" >/dev/null
for i in $(seq 1 15); do
  if curl -fsS "http://127.0.0.1:$WEB_PORT/healthz" >/dev/null 2>&1; then
    echo "healthz OK"; break
  fi
  [ "$i" = 15 ] && { echo "healthz ไม่ผ่าน" >&2; docker logs --tail 50 "$CONTAINER" >&2; exit 1; }
  sleep 1
done
# ลบ image เก่าของ env นี้ เก็บไว้แค่ตัวปัจจุบัน + ก่อนหน้า 1 ตัว (ไว้ rollback)
docker images --format '{{.Repository}}:{{.Tag}}' "auramatch-web" \
  | grep ":${CONTAINER#auramatch-}-" | grep -vx "$IMAGE" | tail -n +2 \
  | xargs -r docker rmi >/dev/null 2>&1 || true
REMOTE

echo "==> เสร็จ: $ENV_NAME ($SHA) -> http://${HOST#*@}:$WEB_PORT"
