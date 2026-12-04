# syntax=docker/dockerfile:1

ARG NODE_VERSION=24-alpine
ARG NGINX_VERSION=stable-alpine

# ---------- Etapa 0: dependencias ----------
FROM node:${NODE_VERSION} AS deps
WORKDIR /workspace

ARG NPM_REGISTRY=https://registry.npmjs.org

COPY package.json package-lock.json ./
RUN --mount=type=cache,target=/root/.npm \
    npm config set registry "${NPM_REGISTRY}" \
 && npm ci --no-audit --no-fund

# ---------- Etapa 1: tests y cobertura ----------
FROM deps AS test
RUN apk add --no-cache chromium \
 && printf '#!/bin/sh\nexec /usr/bin/chromium-browser --no-sandbox --disable-gpu --disable-dev-shm-usage "$@"\n' > /usr/local/bin/chrome-headless \
 && chmod +x /usr/local/bin/chrome-headless

ENV CHROME_BIN=/usr/local/bin/chrome-headless

COPY . .
RUN npx ng test --watch=false --browsers=ChromeHeadless --code-coverage

# ---------- Etapa 2: compilación ----------
FROM deps AS build
ARG REST_API_URL=/petclinic/api/

COPY . .
RUN sed -i "s#REST_API_URL: '.*'#REST_API_URL: '${REST_API_URL}'#" src/environments/environment.prod.ts \
 && npm run build -- --configuration production

# ---------- Etapa 3: servidor web ----------
FROM nginxinc/nginx-unprivileged:${NGINX_VERSION} AS runtime

# Dirección del backend al que nginx reenvía /petclinic/api/
ENV PETCLINIC_API_URL=http://petclinic-rest:9966

COPY nginx/default.conf.template /etc/nginx/templates/default.conf.template
COPY --from=build /workspace/dist/browser/ /usr/share/nginx/html/

EXPOSE 8080

HEALTHCHECK --interval=15s --timeout=5s --retries=3 \
  CMD wget -q --spider http://127.0.0.1:8080/ || exit 1