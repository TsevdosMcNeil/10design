#!/usr/bin/env bash
echo "===== $(hostname) — $(date -Is)"

echo "--- Host web servers"
for s in nginx apache2 caddy traefik; do
  systemctl is-active --quiet "$s" 2>/dev/null && echo "$s: active"
done

echo "--- Host nginx"
if command -v nginx >/dev/null 2>&1; then
  nginx -v 2>&1
  echo "HTTP/2 in loaded config:"
  nginx -T 2>/dev/null | grep -n -i 'http2' || echo "  none"
else
  echo "nginx not installed on host"
fi

echo "--- nginx inside containers"
if command -v docker >/dev/null 2>&1; then
  docker ps --format '{{.Names}}\t{{.Image}}' | while IFS=$'\t' read -r name image; do
    if docker exec "$name" sh -c 'command -v nginx' >/dev/null 2>&1; then
      echo "$name ($image): $(docker exec "$name" nginx -v 2>&1)"
      docker exec "$name" nginx -T 2>/dev/null | grep -i 'http2' || echo "  no http2"
    fi
  done
  echo "--- Ports published to the internet (0.0.0.0 / ::)"
  docker ps --format '{{.Names}}\t{{.Ports}}' | grep -E '0\.0\.0\.0|\[::\]' || echo "  none"
else
  echo "docker not installed"
fi

echo "--- Domains served by host nginx"
# server_name can span several lines: read from "server_name" up to the closing ";"
command -v nginx >/dev/null 2>&1 && nginx -T 2>/dev/null \
  | awk '/^[ \t]*server_name/{f=1} f{print} /;/{f=0}' \
  | sed 's/server_name//; s/;//' | tr -s ' \t' '\n' \
  | grep -v -E '^\s*$|^_$|localhost' | sort -u