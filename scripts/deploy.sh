#!/usr/bin/env bash
# Deploy AuraMatch frontend (branch main)
#
#   scripts/deploy.sh local        build และรันบน Docker ของเครื่องนี้ (เช่น Jenkins บน server)
#   scripts/deploy.sh user@host    build บนเครื่องนี้ -> ส่ง image ทาง ssh -> รันบน server
#                                  (server ไม่ต้องออกอินเทอร์เน็ต)
#
# ตัวแปรที่ override ได้:
#   API_URL   URL backend (default: Render)
#   WEB_PORT  port ที่เปิด (default: 80)
#   REF       git ref ที่จะ build (default: origin/main) ; Jenkins ใช้ REF=HEAD
set -euo pipefail

TARGET="${1:-${DEPLOY_HOST:-}}"
[ -n "$TARGET" ] || { echo "usage: $0 <local|user@host>" >&2; exit 1; }

API_URL="${API_URL:-https://auramatch-backend-sb6o.onrender.com}"
WEB_PORT="${WEB_PORT:-80}"
REF="${REF:-origin/main}"
CONTAINER="auramatch-web"

cd "$(git rev-parse --show-toplevel)"

if [ "$TARGET" = local ]; then
  on_target() { bash -s -- "$@"; }
  target_arch() { uname -m; }
else
  # ใช้ ssh connection เดียวตลอดสคริปต์ -> ถามรหัสผ่านครั้งเดียว
  SOCK="$(mktemp -u "${TMPDIR:-/tmp}/auramatch-ssh.XXXXXX")"
  SSH=(ssh -o ControlMaster=auto -o ControlPath="$SOCK" -o ControlPersist=120
           -o StrictHostKeyChecking=accept-new)
  trap '"${SSH[@]}" -O exit "$TARGET" 2>/dev/null || true' EXIT
  on_target() { "${SSH[@]}" "$TARGET" bash -s -- "$@"; }
  target_arch() { "${SSH[@]}" "$TARGET" uname -m; }
  echo "==> เชื่อมต่อ $TARGET"
fi

ARCH="$(target_arch)"
case "$ARCH" in
  x86_64|amd64)  PLATFORM=linux/amd64 ;;
  aarch64|arm64) PLATFORM=linux/arm64 ;;
  *) echo "ไม่รองรับสถาปัตยกรรม $ARCH" >&2; exit 1 ;;
esac

if [[ "$REF" == origin/* ]]; then
  echo "==> git fetch ${REF#origin/}"
  git fetch -q origin "${REF#origin/}"
fi
SHA="$(git rev-parse --short "$REF")"
IMAGE="auramatch-web:$SHA"

echo "==> build $IMAGE ($PLATFORM) จาก $REF"
# build จาก git archive -> ได้โค้ดตาม commit นั้นตรง ๆ ไม่ปนไฟล์ที่ยังไม่ commit
git archive --format=tar "$REF" | docker build --platform "$PLATFORM" \
  --build-arg API_URL="$API_URL" -t "$IMAGE" -

if [ "$TARGET" != local ]; then
  echo "==> ส่ง image ขึ้น server"
  docker save "$IMAGE" | gzip | "${SSH[@]}" "$TARGET" 'gunzip | docker load'
fi

echo "==> รัน $CONTAINER ที่ port $WEB_PORT"
on_target "$CONTAINER" "$IMAGE" "$WEB_PORT" "$API_URL" <<'REMOTE'
set -euo pipefail
CONTAINER="$1" IMAGE="$2" WEB_PORT="$3" API_URL="$4"
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
# container ชื่อเก่าจากตอนแยก dev/uat/prod (จับ port อยู่)
docker rm -f auramatch-prod auramatch-uat auramatch-dev >/dev/null 2>&1 || true
docker run -d --name "$CONTAINER" --restart unless-stopped \
  -p "$WEB_PORT:80" -e API_URL="$API_URL" "$IMAGE" >/dev/null
for i in $(seq 1 15); do
  if docker exec "$CONTAINER" wget -q -O /dev/null http://127.0.0.1/healthz 2>/dev/null; then
    echo "healthz OK"; break
  fi
  [ "$i" = 15 ] && { echo "healthz ไม่ผ่าน" >&2; docker logs --tail 50 "$CONTAINER" >&2; exit 1; }
  sleep 1
done
# ลบ image เก่า เก็บไว้แค่ตัวปัจจุบัน + ก่อนหน้า 1 ตัว (ไว้ rollback)
docker images --format '{{.Repository}}:{{.Tag}}' auramatch-web \
  | grep -vx "$IMAGE" | grep -v ':latest$' | tail -n +2 \
  | xargs -r docker rmi >/dev/null 2>&1 || true
REMOTE

if [ "$TARGET" = local ]; then SHOWN=localhost; else SHOWN="${TARGET#*@}"; fi
echo "==> เสร็จ: $SHA -> http://$SHOWN:$WEB_PORT"
