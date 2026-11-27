# cherry-ui production image: Vite build served by nginx with /api fan-out.
# Build context is the repository root so the nginx config can be shared.
FROM node:20-alpine AS build

WORKDIR /app

COPY cherry-ui/package.json cherry-ui/package-lock.json ./
RUN npm ci --no-audit --no-fund || npm install --no-audit --no-fund

COPY cherry-ui/ .
RUN npm run build

FROM nginx:1.27-alpine

COPY deploy/docker/nginx.conf /etc/nginx/nginx.conf
COPY --from=build /app/dist /usr/share/nginx/html

EXPOSE 80
