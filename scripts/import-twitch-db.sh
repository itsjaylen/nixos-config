#!/usr/bin/env bash
set -euo pipefail

CONTAINER="${CONTAINER:-twitch-log-stats-pg}"
LOCAL_USER="${LOCAL_USER:-twitchstats}"
LOCAL_DB="${LOCAL_DB:-twitchstats}"
SERVER_HOST="${SERVER_HOST:-root@192.168.50.188}"
REMOTE_DB="${REMOTE_DB:-twitch-event-listener}"
REMOTE_USER="${REMOTE_USER:-twitch-event-listener}"
REMOTE_API="${REMOTE_API:-http://192.168.50.188:8026}"

AUTO_YES=0
for arg in "$@"; do
  case "$arg" in
    -y|--yes) AUTO_YES=1 ;;
    -h|--help)
      cat <<EOF
Usage: $0 [-y|--yes]

Dumps the local Docker PostgreSQL database ($CONTAINER/$LOCAL_DB) and imports it
into $SERVER_HOST ($REMOTE_DB), handling PG 17 -> PG 16 compatibility and ownership.

Environment overrides:
  CONTAINER    Local Docker container name (default: $CONTAINER)
  LOCAL_USER   Local PostgreSQL user       (default: $LOCAL_USER)
  LOCAL_DB     Local PostgreSQL database   (default: $LOCAL_DB)
  SERVER_HOST  SSH target                  (default: $SERVER_HOST)
  REMOTE_USER  Remote PostgreSQL role      (default: $REMOTE_USER)
  REMOTE_DB    Remote PostgreSQL database  (default: $REMOTE_DB)
  REMOTE_API   Service base URL to verify  (default: $REMOTE_API)
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

if [[ "$(docker inspect -f '{{.State.Running}}' "$CONTAINER" 2>/dev/null || true)" != "true" ]]; then
  echo "Error: local Docker container '$CONTAINER' is not running." >&2
  echo "Start it first with:" >&2
  echo "  docker compose -f /home/jaylen/gits/twitch-sub-listener/docker-compose.yml up -d" >&2
  exit 1
fi

if [[ $AUTO_YES -ne 1 ]]; then
  echo "This will OVERWRITE database '$REMOTE_DB' on $SERVER_HOST with local '$CONTAINER/$LOCAL_DB'."
  read -r -p "Continue? [y/N] " reply
  if [[ ! "$reply" =~ ^[Yy]$ ]]; then
    echo "Aborted."
    exit 0
  fi
fi

DUMP_FILE="$(mktemp /tmp/twitchstats-XXXXXX.sql.gz)"
SERVICES_STOPPED=0

cleanup() {
  rm -f "$DUMP_FILE"
  if [[ $SERVICES_STOPPED -eq 1 ]]; then
    echo "==> Ensuring remote services are running"
    ssh "$SERVER_HOST" "systemctl start twitch-event-listener-web twitch-event-listener-worker" || true
  fi
}
trap cleanup EXIT

echo "==> Dumping local database '$LOCAL_DB' from container '$CONTAINER'"
docker exec "$CONTAINER" pg_dump \
  -U "$LOCAL_USER" \
  -d "$LOCAL_DB" \
  --no-owner \
  --no-privileges \
  --clean \
  --if-exists \
  | grep -v '^SET transaction_timeout' \
  | gzip -c >"$DUMP_FILE"

DUMP_SIZE="$(du -h "$DUMP_FILE" | cut -f1)"
echo "    Dump size: $DUMP_SIZE"

echo "==> Checking remote database '$REMOTE_DB' on $SERVER_HOST"
ssh "$SERVER_HOST" "sudo -u '$REMOTE_USER' psql -d '$REMOTE_DB' -c 'SELECT 1;' >/dev/null"

echo "==> Stopping twitch-event-listener services on $SERVER_HOST"
ssh "$SERVER_HOST" "systemctl stop twitch-event-listener-worker twitch-event-listener-web"
SERVICES_STOPPED=1

echo "==> Importing dump into '$REMOTE_DB' on $SERVER_HOST"
ssh "$SERVER_HOST" "gunzip -c | sudo -u '$REMOTE_USER' psql -v ON_ERROR_STOP=1 -d '$REMOTE_DB' >/dev/null" <"$DUMP_FILE"

echo "==> Starting twitch-event-listener services on $SERVER_HOST"
ssh "$SERVER_HOST" "systemctl start twitch-event-listener-web twitch-event-listener-worker"
SERVICES_STOPPED=0

echo "==> Verifying $REMOTE_API/api/stats"
for _ in 1 2 3 4 5; do
  if curl -fsS "$REMOTE_API/api/stats" >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

if command -v jq >/dev/null 2>&1; then
  curl -fsS "$REMOTE_API/api/stats" | jq .
else
  curl -fsS "$REMOTE_API/api/stats"
  echo
fi

echo "==> Done"
