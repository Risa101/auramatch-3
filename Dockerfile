# syntax=docker/dockerfile:1

# ---------- Stage 1: build the Vite app ----------
FROM node:22-alpine AS build
WORKDIR /app

# URL ของ backend (Flask) ที่จะฝังลงใน bundle ตอน build
ARG API_URL=https://auramatch-backend-sb6o.onrender.com
ENV PRODUCTION_API_URL=$API_URL

COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund

COPY . .
RUN npm test && npm run build

# ---------- Stage 2: serve with nginx ----------
FROM nginx:1.27-alpine AS runtime

ARG API_URL=https://auramatch-backend-sb6o.onrender.com
# ใช้ใน CSP (connect-src) ของ nginx -- ค่าเริ่มต้นตรงกับที่ฝังตอน build
ENV API_URL=$API_URL

# nginx image จะ envsubst ไฟล์ *.template -> /etc/nginx/conf.d/ ตอน start
COPY docker/nginx/default.conf.template /etc/nginx/templates/default.conf.template
COPY docker/nginx/security-headers.inc.template /etc/nginx/templates/security-headers.inc.template
COPY --from=build /app/dist /usr/share/nginx/html

EXPOSE 80
HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1/healthz || exit 1
