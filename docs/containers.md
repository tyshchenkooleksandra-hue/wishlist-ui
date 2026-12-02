# Лабораторна 5 — контейнеризація (wishlist-ui)

Образ інтерфейсу. Стек цілком (compose, том, діагностика) описано в
[wishlist-api/docs/containers.md](https://github.com/tyshchenkooleksandra-hue/wishlist-api/blob/main/docs/containers.md).

## Образ UI

[`Dockerfile`](../Dockerfile), [`nginx.conf`](../nginx.conf), [`.dockerignore`](../.dockerignore).

| Вимога | Як виконано |
|---|---|
| Багатоетапна збірка, стадія `build` | `FROM node:24-alpine AS build` |
| Залежності за lock-файлом | `COPY package.json package-lock.json` → `npm ci`, потім код |
| Адреса API — аргумент збірки | `ARG VITE_API_BASE` → `ENV` → `npm run build` |
| Фінальний образ — лише вебсервер і статика | `nginxinc/nginx-unprivileged:1.30-alpine` + `COPY --from=build /app/dist` |
| Оновлення сторінки не дає 404 | `try_files $uri $uri/ /index.html` у `nginx.conf` |
| Не root | nginx-unprivileged працює від користувача `nginx` на порту 8080 |

Збірка окремо від compose:

```bash
docker build --build-arg VITE_API_BASE=http://localhost:8000 -t wishlist-ui .
docker run --rm -p 8080:8080 wishlist-ui
```

### Розміри

```bash
docker build --target build -t wishlist-ui:build .
docker image ls
docker run --rm wishlist-ui:build sh -c 'du -sh node_modules dist src'
```

| Образ | Розмір |
|---|---|
| стадія `build` (`wishlist-ui:build`) | 582 MB |
| фінальний (`wishlist-ui:local`) | 90.4 MB |

Найбільше в стадії збірки займає `node_modules` — **155.5 MB** (для порівняння: зібраний `dist` — 172 KB).
Разом з Node.js усе це залишається у стадії `build`: у фінальний образ потрапляє лише `dist`.

### Перевірка SPA-маршрутів

```text
$ for p in / /login /some/deep/route /assets/nope.js; do curl -s -o /dev/null -w "$p -> %{http_code}\n" localhost:8080$p; done
/ -> 200
/login -> 200
/some/deep/route -> 200
/assets/nope.js -> 404

$ docker compose exec ui whoami
nginx
```

Маршрути Vue (`createWebHistory`) існують лише в JavaScript. Без `try_files` nginx шукав би на
диску файл `/login`, не знаходив і повертав 404. Тепер для будь-якого невідомого шляху віддається
`index.html`, а роутер показує потрібну сторінку. Для `/assets/` fallback вимкнено: відсутній
скрипт має давати чесний 404, а не HTML.

### Чому адресу API не можна задати через `environment` у compose

`VITE_API_BASE` Vite підставляє в JavaScript **під час збірки** (`npm run build`): у `dist` уже
лежить готовий рядок `http://localhost:8000`. У фінальному образі є лише nginx і статичні файли —
немає Node і немає процесу, який міг би прочитати змінну середовища під час запуску й переписати код.
Тому `environment: VITE_API_BASE=…` у compose нічого не змінить; адресу передають через
`build.args`, і для іншої адреси образ треба перезібрати.

До того ж цей код виконується **в браузері користувача**, а не в мережі compose. Тому адреса —
`http://localhost:8000` (опублікований порт на машині користувача), а не `http://api:8000`:
ім'я `api` розв'язує лише DNS усередині мережі Docker, браузер про нього не знає.

## Образ у реєстрі

Задачі `image` і `scan` у [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) — так само, як в API:
PR — лише збірка; main — `sha-<коміт>` і `main`; тег `v*` — `1.0.0`, `1.0`, `1`, `latest`.
Задача чекає на `lint`, `types` і `build`. Образ — amd64 + arm64 (бонус 3), Trivy-звіт — артефакт `trivy-report` (бонус 2).
Реліз — [v1.0.0](https://github.com/tyshchenkooleksandra-hue/wishlist-ui/releases/tag/v1.0.0).

<!-- REGISTRY-PROOF -->
