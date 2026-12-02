#!/usr/bin/env bash
# Deploy AuraMatch frontend
#
#   scripts/deploy.sh <dev|uat|prod> <user@host|local>
#
#   user@host  build บนเครื่องนี้ -> ส่ง image ทาง ssh -> รันบน server (server ไม่ต้องออกเน็ต)
#   local      build และรันบน Docker ของเครื่องนี้เลย (เช่น Jenkins ที่อยู่บน server เอง)
#
# ตัวแปรที่ override ได้:
#   API_URL   URL backend (default: Render)
#   WEB_PORT  port ที่เปิด (default: prod=80, uat=8082, dev=8081)
#   REF       git ref ที่จะ build (default: origin/<env>) ; Jenkins ใช้ REF=HEAD
set -euo pipefail

usage() { echo "usage: $0 <dev|uat|prod> <user@host|local>" >&2; exit 1; }

ENV_NAME="${1:-}"
TARGET="${2:-${DEPLOY_HOST:-}}"
case "$ENV_NAME" in
  prod) DEFAULT_PORT=80 ;;
  uat)  DEFAULT_PORT=8082 ;;
  dev)  DEFAULT_PORT=8081 ;;
  *) usage ;;
esac
[ -n "$TARGET" ] || usage

API_URL="${API_URL:-https://auramatch-backend-sb6o.onrender.com}"
WEB_PORT="${WEB_PORT:-$DEFAULT_PORT}"
REF="${REF:-origin/$ENV_NAME}"
CONTAINER="auramatch-$ENV_NAME"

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
IMAGE="auramatch-web:$ENV_NAME-$SHA"

echo "==> build $IMAGE ($PLATFORM) จาก $REF"
# build จาก git archive -> ได้โค้ดตาม commit นั้นตรง ๆ ไม่ปนไฟล์ที่ยังไม่ commit
git archive --format=tar "$REF" | docker build --platform "$PLATFORM" \
  --build-arg API_URL="$API_URL" -t "$IMAGE" -

if [ "$TARGET" != local ]; then
  echo "==> ส่ง image ขึ้น server"
  docker save "$IMAGE" | gzip | "${SSH[@]}" "$TARGET" 'gunzip | docker load'
fi

echo "==> รัน $CONTAINER ที่ port $WEB_PORT"
on_target "$CONTAINER" "$IMAGE" "$WEB_PORT" "$API_URL" "$ENV_NAME" <<'REMOTE'
set -euo pipefail
CONTAINER="$1" IMAGE="$2" WEB_PORT="$3" API_URL="$4" ENV_NAME="$5"
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
docker run -d --name "$CONTAINER" --restart unless-stopped \
  -p "$WEB_PORT:80" -e API_URL="$API_URL" "$IMAGE" >/dev/null
for i in $(seq 1 15); do
  if docker exec "$CONTAINER" wget -q -O /dev/null http://127.0.0.1/healthz 2>/dev/null; then
    echo "healthz OK"; break
  fi
  [ "$i" = 15 ] && { echo "healthz ไม่ผ่าน" >&2; docker logs --tail 50 "$CONTAINER" >&2; exit 1; }
  sleep 1
done
# ลบ image เก่าของ env นี้ เก็บไว้แค่ตัวปัจจุบัน + ก่อนหน้า 1 ตัว (ไว้ rollback)
docker images --format '{{.Repository}}:{{.Tag}}' auramatch-web \
  | grep ":$ENV_NAME-" | grep -vx "$IMAGE" | tail -n +2 \
  | xargs -r docker rmi >/dev/null 2>&1 || true
REMOTE

if [ "$TARGET" = local ]; then HOSTNAME_SHOWN=localhost; else HOSTNAME_SHOWN="${TARGET#*@}"; fi
echo "==> เสร็จ: $ENV_NAME ($SHA) -> http://$HOSTNAME_SHOWN:$WEB_PORT"
