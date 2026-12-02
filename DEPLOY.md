# Deploy AuraMatch (frontend) ด้วย Docker

image นี้ build React/Vite เป็นไฟล์ static แล้ว serve ด้วย nginx
(SPA fallback + security headers ชุดเดียวกับ `vercel.json`)
backend (Flask) ไม่ได้อยู่ใน repo นี้ -- ค่าเริ่มต้นชี้ไป `https://auramatch-backend-sb6o.onrender.com`

## วิธีที่ 1: clone บน server แล้ว build ที่นั่น (แนะนำ)

```bash
# บน server (ต้องมี docker + docker compose plugin)
git clone https://github.com/Risa101/auramatch-3.git
cd auramatch-3
docker compose up -d --build        # เปิดที่ port 80
```

อัปเดตเวอร์ชันใหม่:

```bash
git pull && docker compose up -d --build
```

## วิธีที่ 2: build บนเครื่องตัวเอง แล้วส่ง image ขึ้น server

Mac (Apple Silicon) เป็น arm64 แต่ server ส่วนใหญ่เป็น amd64 -- ต้องระบุ platform

```bash
docker build --platform linux/amd64 -t auramatch-web:latest .
docker save auramatch-web:latest | gzip | ssh user@SERVER 'gunzip | docker load'
ssh user@SERVER 'docker rm -f auramatch-web; docker run -d --name auramatch-web --restart unless-stopped -p 80:80 auramatch-web:latest'
```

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
