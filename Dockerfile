# syntax=docker/dockerfile:1

ARG NODE_VERSION=24-alpine
ARG NGINX_VERSION=stable-alpine

# ---------- Etapa 1: compilación ----------
FROM node:${NODE_VERSION} AS build
WORKDIR /workspace

ARG NPM_REGISTRY=https://registry.npmjs.org
# URL de la API que usará el navegador. Por defecto es relativa y nginx la reenvía al backend.
ARG REST_API_URL=/petclinic/api/

# Primero solo los manifiestos, para cachear node_modules
COPY package.json package-lock.json ./
RUN --mount=type=cache,target=/root/.npm \
    npm config set registry "${NPM_REGISTRY}" \
 && npm ci --no-audit --no-fund

COPY . .
RUN sed -i "s#REST_API_URL: '.*'#REST_API_URL: '${REST_API_URL}'#" src/environments/environment.prod.ts \
 && npm run build -- --configuration production

# ---------- Etapa 2: servidor web ----------
FROM nginxinc/nginx-unprivileged:${NGINX_VERSION}

# Dirección del backend al que nginx reenvía /petclinic/api/
ENV PETCLINIC_API_URL=http://petclinic-rest:9966

COPY nginx/default.conf.template /etc/nginx/templates/default.conf.template
COPY --from=build /workspace/dist/browser/ /usr/share/nginx/html/

EXPOSE 8080

HEALTHCHECK --interval=15s --timeout=5s --retries=3 \
  CMD wget -q --spider http://127.0.0.1:8080/ || exit 1
