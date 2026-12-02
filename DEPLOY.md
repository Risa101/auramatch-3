# Deploy AuraMatch (frontend) ด้วย Docker

image นี้ build React/Vite เป็นไฟล์ static แล้ว serve ด้วย nginx
(SPA fallback + security headers ชุดเดียวกับ `vercel.json`)
backend (Flask) ไม่ได้อยู่ใน repo นี้ -- ค่าเริ่มต้นชี้ไป `https://auramatch-backend-sb6o.onrender.com`

ใช้ branch เดียวคือ `main` -- deploy คือเอาโค้ดล่าสุดของ `main` ขึ้นไปรัน (container `auramatch-web`, port 80)

## วิธีที่ 1: Jenkins (ให้ใครก็กด deploy ได้)

Jenkins เปิดโล่ง ไม่มี login (ตั้งใจไว้สำหรับเครือข่ายปิด) มี job `auramatch-deploy` สร้างไว้ให้แล้ว

```bash
# บน server
cd auramatch-3/jenkins
docker compose up -d --build        # -> http://SERVER:8080
```

เข้า http://SERVER:8080 -> `auramatch-deploy` -> **Build Now**
Jenkins จะดึง `main` ล่าสุด -> `npm test` + build image -> รันเว็บที่ port 80 -> เช็ค `/healthz`

ค่าเริ่มต้น `DEPLOY_TARGET=local` = deploy ลง Docker เครื่องเดียวกับ Jenkins
ถ้า Jenkins อยู่คนละเครื่องกับเว็บ ให้ตั้ง `DEPLOY_TARGET: user@SERVER` ใน `jenkins/docker-compose.yml`
และใส่ SSH key ไว้ที่ `/root/.ssh/` ใน container Jenkins

> Jenkins ต้องเข้า github.com, Docker Hub และ registry.npmjs.org ได้ (ดึงโค้ด / base image / npm)

## วิธีที่ 2: สคริปต์จากเครื่องตัวเอง (server ไม่ต้องออกอินเทอร์เน็ต)

เครื่องที่รันต้องมี Docker และ SSH เข้า server ได้; server ต้องมี Docker

```bash
scripts/deploy.sh user@SERVER       # build จาก origin/main -> ส่ง image ทาง ssh -> port 80
```

ตั้ง SSH key ไว้จะได้ไม่ต้องพิมพ์รหัสผ่าน: `ssh-copy-id user@SERVER`

## วิธีที่ 3: clone บน server แล้ว build ที่นั่น

```bash
git clone https://github.com/Risa101/auramatch-3.git && cd auramatch-3
docker compose up -d --build
# อัปเดต: git pull && docker compose up -d --build
```

## Rollback

เก็บ image ก่อนหน้าไว้ 1 ตัวบน server

```bash
docker images auramatch-web                       # ดู tag ก่อนหน้า เช่น auramatch-web:a6e5b3b
docker rm -f auramatch-web
docker run -d --name auramatch-web --restart unless-stopped -p 80:80 auramatch-web:a6e5b3b
```

## CI

GitHub Actions (`.github/workflows/ci.yml`) รันทุก push / PR เข้า `main`:
`npm test` + `npm run build` + build Docker image แล้วทดสอบ `/healthz`, SPA route, security headers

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
