# Deploy AuraMatch (frontend) ด้วย Docker

image นี้ build React/Vite เป็นไฟล์ static แล้ว serve ด้วย nginx
(SPA fallback + security headers ชุดเดียวกับ `vercel.json`)
backend (Flask) ไม่ได้อยู่ใน repo นี้ -- ค่าเริ่มต้นชี้ไป `https://auramatch-backend-sb6o.onrender.com`

## วิธีที่ 1: สคริปต์ deploy จากเครื่องเรา (server ไม่ต้องออกอินเทอร์เน็ต) -- แนะนำ

ใช้กับ server ที่อยู่ในเครือข่ายภายในและออก HTTPS ไม่ได้ (clone / docker pull / npm ไม่ได้)
เครื่องที่รันสคริปต์ต้องมี Docker และ SSH เข้า server ได้; server ต้องมี Docker

```bash
scripts/deploy.sh prod user@SERVER     # build จาก origin/prod -> port 80
scripts/deploy.sh uat  user@SERVER     # build จาก origin/uat  -> port 8082
scripts/deploy.sh dev  user@SERVER     # build จาก origin/dev  -> port 8081
```

สคริปต์จะ: fetch branch -> build image (เลือก amd64/arm64 ตาม server ให้เอง) ->
ส่ง image ทาง ssh -> รัน container `auramatch-<env>` -> เช็ค `/healthz`
เก็บ image ก่อนหน้าไว้ 1 ตัวบน server สำหรับ rollback

ตั้ง SSH key ไว้จะได้ไม่ต้องพิมพ์รหัสผ่าน: `ssh-copy-id user@SERVER`

Rollback (บน server):

```bash
docker images auramatch-web                       # ดู tag ก่อนหน้า เช่น prod-1f5e3ce
docker rm -f auramatch-prod
docker run -d --name auramatch-prod --restart unless-stopped -p 80:80 auramatch-web:prod-1f5e3ce
```

## วิธีที่ 2: clone บน server แล้ว build ที่นั่น

ใช้ได้เมื่อ server เข้า github.com, Docker Hub และ registry.npmjs.org ได้

```bash
git clone -b prod https://github.com/Risa101/auramatch-3.git
cd auramatch-3
docker compose up -d --build        # เปิดที่ port 80
# อัปเดต: git pull && docker compose up -d --build
```

## Branch และ CI

`dev` -> `release` -> `uat` -> `prod` (และ `main`)
GitHub Actions (`.github/workflows/ci.yml`) รันทุก push / PR เข้า branch เหล่านี้:
`npm test` + `npm run build` + build Docker image แล้วทดสอบ `/healthz`, SPA route, security headers
การ deploy ขึ้น server ภายในทำด้วย `scripts/deploy.sh` (GitHub เข้าถึง server ในเครือข่ายภายในไม่ได้)

## ตั้งค่า

สร้างไฟล์ `.env` ข้าง `docker-compose.yml` (หรือ export ก่อนรัน):

| ตัวแปร     | ค่าเริ่มต้น                                      | ใช้ทำอะไร |
|-----------|-----------------------------------------------|----------|
| `API_URL` | `https://auramatch-backend-sb6o.onrender.com` | URL backend -- ฝังลง bundle ตอน build และใส่ใน CSP `connect-src` |
| `WEB_PORT`| `80`                                          | port บน server ที่จะเปิด |

เปลี่ยน `API_URL` แล้วต้อง build ใหม่ (`docker compose up -d --build`)
ค่า `VITE_FIREBASE_*` / `VITE_GEMINI_PROMPT` ใส่ใน `.env` ได้เหมือนเดิม -- Vite จะอ่านตอน build

## HTTPS / domain

container ฟังแค่ HTTP port 80 ถ้าต้องการ HTTPS ให้วาง reverse proxy ข้างหน้า
(เช่น Caddy, nginx + certbot, หรือ Cloudflare) แล้วตั้ง `WEB_PORT=8080` ให้ proxy ส่งต่อมา
อย่าลืมเพิ่ม domain ใหม่ใน Firebase Console > Authentication > Authorized domains
ไม่งั้น Google/Facebook login จะใช้ไม่ได้ และ backend ต้องอนุญาต CORS จาก domain นี้ด้วย

## หมายเหตุ

- เปิดผ่าน `localhost` / `127.0.0.1` แล้ว frontend จะยิง API แบบ relative path (ออกแบบไว้ใช้คู่ Vite dev proxy)
  ทำให้ API ไม่ทำงานตอนทดสอบ container บนเครื่องตัวเอง -- ต้องเปิดผ่าน IP หรือ domain จริงของ server
- health check: `GET /healthz` -> `ok`
