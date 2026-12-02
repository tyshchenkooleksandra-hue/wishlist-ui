# syntax=docker/dockerfile:1
# ---------- Стадія build: Node потрібен лише щоб зібрати статику ----------
FROM node:24-alpine AS build
WORKDIR /app

# Спершу лише маніфести: зміна коду не перевстановлює залежності — шар береться з кешу
COPY package.json package-lock.json ./
# npm ci ставить рівно те, що в package-lock.json
RUN npm ci

COPY . .

# Адресу API Vite вшиває у JavaScript під час збірки — тому це ARG, а не змінна запуску.
# Її використовує браузер користувача, тож це адреса, видима з його машини.
ARG VITE_API_BASE=http://localhost:8000
ENV VITE_API_BASE=${VITE_API_BASE}
RUN npm run build

# ---------- Фінальний образ: лише nginx і зібрані файли ----------
# unprivileged — nginx працює не від root і слухає порт 8080
FROM nginxinc/nginx-unprivileged:1.30-alpine

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/dist /usr/share/nginx/html

EXPOSE 8080
CMD ["nginx", "-g", "daemon off;"]
