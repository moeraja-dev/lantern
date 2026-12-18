#!/usr/bin/env bash
# Lantern server setup: AI assistant + support tickets + emails + WordPress.
# Safe to run again: it keeps your settings and data.
set -euo pipefail
SITE="${SITE:-lantern.minz.email}"
API="${API:-api.lantern.minz.email}"
REPO="https://raw.githubusercontent.com/moeraja-dev/lantern/main/server"
DIR=/opt/lantern
CADDY_CONTAINER=minzmail-caddy-1
CADDYFILE=/opt/minzmail/Caddyfile

green(){ printf "\n\033[1;32m%s\033[0m\n" "$*"; }
warn(){ printf "\033[1;33m%s\033[0m\n" "$*"; }

[ "$(id -u)" = 0 ] || { echo "Run this as root."; exit 1; }
command -v docker >/dev/null || { echo "Docker isn't installed."; exit 1; }

green "1/6  Checking your DNS records"
IP=$(curl -s4 https://ifconfig.me || true)
for h in "$SITE" "$API"; do
  R=$(getent ahostsv4 "$h" | awk '{print $1; exit}' || true)
  if [ "$R" = "$IP" ]; then echo "  $h -> $R  OK"; else warn "  $h points to '${R:-nothing}', this server is $IP. HTTPS will start working once the DNS record updates."; fi
done

green "2/6  Downloading Lantern"
mkdir -p "$DIR/api/templates" "$DIR/data"
for f in docker-compose.yml api/app.py api/knowledge.md api/Dockerfile api/requirements.txt \
         api/templates/ticket_received.html api/templates/ticket_reply.html; do
  curl -fsSL "$REPO/$f" -o "$DIR/$f"
done
echo "  done"

green "3/6  Your secret keys (what you type stays hidden and stays on this server)"
ENVF="$DIR/.env"
touch "$ENVF"; chmod 600 "$ENVF"
getv(){ grep -E "^$1=" "$ENVF" | head -1 | cut -d= -f2- || true; }
ask(){ # name, prompt
  local cur; cur=$(getv "$1")
  if [ -n "$cur" ]; then read -rp "  $2 already saved. Replace it? [y/N] " yn; [ "${yn,,}" = y ] || { echo "$cur"; return; }; fi
  local v=""; while [ -z "$v" ]; do read -rsp "  $2: " v </dev/tty; echo >&2; done
  echo "$v"
}
GMAIL=$(ask GMAIL_APP_PASSWORD "Gmail app password for paylantern@gmail.com" | tr -d ' ')
CLAUDE=$(ask ANTHROPIC_API_KEY "Claude API key (starts with sk-ant-)")
ADMIN=$(ask ADMIN_PASSWORD "Choose a password for your ticket admin page")
DBR=$(getv DB_ROOT_PASSWORD); [ -n "$DBR" ] || DBR=$(openssl rand -hex 24)
DBP=$(getv DB_PASSWORD); [ -n "$DBP" ] || DBP=$(openssl rand -hex 24)
cat > "$ENVF" <<EOF
SUPPORT_EMAIL=paylantern@gmail.com
GMAIL_APP_PASSWORD=$GMAIL
ANTHROPIC_API_KEY=$CLAUDE
ADMIN_PASSWORD=$ADMIN
LANTERN_MODEL=claude-haiku-5-5
LANTERN_DB=/data/lantern.db
DB_ROOT_PASSWORD=$DBR
DB_PASSWORD=$DBP
EOF
chmod 600 "$ENVF"
echo "  saved to $ENVF (only root can read it)"

green "4/6  Starting Lantern (first time takes 2-4 minutes)"
cd "$DIR"
docker compose --env-file .env up -d --build
echo "  running: $(docker ps --format '{{.Names}}' | grep -c '^lantern-') Lantern containers"

green "5/6  Adding Lantern's addresses to Caddy (your email app is untouched)"
if grep -q "# LANTERN START" "$CADDYFILE"; then
  echo "  already added"
else
  cp "$CADDYFILE" "$CADDYFILE.before-lantern.$(date +%s)"
  cat >> "$CADDYFILE" <<EOF

# LANTERN START
$SITE {
	reverse_proxy lantern-wp:80
}

$API {
	reverse_proxy lantern-api:8080
}
# LANTERN END
EOF
fi
DEST=$(docker inspect "$CADDY_CONTAINER" --format '{{range .Mounts}}{{.Source}}|{{.Destination}}{{"\n"}}{{end}}' | awk -F'|' -v f="$CADDYFILE" -v d="$(dirname "$CADDYFILE")" '$1==f{print $2; exit} $1==d{print $2"/Caddyfile"; exit}')
DEST=${DEST:-/etc/caddy/Caddyfile}
if docker exec "$CADDY_CONTAINER" caddy validate --config "$DEST" --adapter caddyfile >/dev/null 2>&1; then
  docker exec "$CADDY_CONTAINER" caddy reload --config "$DEST" --adapter caddyfile
  echo "  Caddy reloaded"
else
  warn "  Caddy didn't accept the new config, so I put the old one back. Send this output to Claude."
  LAST=$(ls -t "$CADDYFILE".before-lantern.* | head -1); cp "$LAST" "$CADDYFILE"
  docker exec "$CADDY_CONTAINER" caddy validate --config "$DEST" --adapter caddyfile || true
  exit 1
fi

green "6/6  Checking it works"
sleep 8
docker exec lantern-api python -c "import urllib.request;print('  API:', urllib.request.urlopen('http://localhost:8080/health').read().decode())" || warn "  API not answering yet"
for i in 1 2 3 4 5 6; do
  if curl -fs "https://$API/health" >/dev/null 2>&1; then echo "  https://$API is live"; break; fi
  sleep 10
done

green "All done!"
echo "  Website setup:   https://$SITE/wp-admin/install.php   (pick your WordPress admin login there)"
echo "  Ticket admin:    https://$API/admin   (user: admin, password: the one you just chose)"
echo "  Test the AI:     curl -s https://$API/health"
