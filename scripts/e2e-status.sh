#!/bin/sh
# End-to-end over HTTP against the status example: the public board, the JSON API, the PDF, the
# editor's session and CSRF gates, and a state change that reaches the page.
#
#   scripts/e2e-status.sh              # needs build/signal
#   PORT=9001 scripts/e2e-status.sh
set -e

PORT=${PORT:-8073}
BIN=${BIN:-build/signal}
DIR=${DIR:-/tmp/signal-e2e}
EMAIL=me@signal.test
PASSWORD=status-page-pass

if [ ! -x "$BIN" ]; then
  echo "no binary at $BIN — run: blood build status.main -o build/signal" >&2
  exit 1
fi

rm -rf "$DIR" && mkdir -p "$DIR" && cp "$BIN" "$DIR/signal"
cd "$DIR"
setsid env SIGNAL_ADMIN_EMAIL="$EMAIL" SIGNAL_ADMIN_PASSWORD="$PASSWORD" \
  SIGNAL_INSECURE_COOKIES=1 ./signal --port "$PORT" > server.log 2>&1 < /dev/null &
for _ in $(seq 1 40); do
  curl -fsS "http://127.0.0.1:$PORT/healthz" > /dev/null 2>&1 && break
  sleep 0.25
done

if grep -q "could not serve" server.log; then
  echo "port $PORT is taken, or the server could not bind it; pick another with PORT=..." >&2
  exit 1
fi

B=http://127.0.0.1:$PORT
csrf() { grep -o 'name="csrf" value="[a-f0-9]*"' | head -1 | sed 's/.*value="//; s/"//'; }
show() { printf '%-28s %s\n' "$1" "$2"; }

show "board" "$(curl -s -o board.html -w '%{http_code} %{size_download}' $B/)"
grep -q "All systems operational" board.html && show "  board says" "All systems operational"
show "history" "$(curl -s -o /dev/null -w '%{http_code}' $B/history)"
show "api/status" "$(curl -s -o api.json -w '%{http_code} %{size_download}' $B/api/status)"
show "api/services/api" "$(curl -s -o one.json -w '%{http_code}' $B/api/services/api)"
show "api/services/unknown" "$(curl -s -o /dev/null -w '%{http_code}' $B/api/services/unknown)"
show "report.pdf" "$(curl -s -o report.pdf -w '%{http_code} %{content_type} %{size_download}' $B/report.pdf)"
show "stylesheet" "$(curl -s -o /dev/null -w '%{http_code} %{size_download}' $B/assets/signal.css)"
show "anonymous editor" "$(curl -s -o /dev/null -w '%{http_code}' $B/admin)"
show "login" "$(curl -s -c jar.txt -o /dev/null -w '%{http_code}' -X POST -d "email=$EMAIL&password=$PASSWORD" $B/login)"
show "editor" "$(curl -s -b jar.txt -c jar.txt -o editor.html -w '%{http_code}' $B/admin)"

T=$(csrf < editor.html)
show "set degraded" "$(curl -s -b jar.txt -o /dev/null -w '%{http_code}' -X POST -d "csrf=$T&state=degraded" $B/admin/services/1/state)"
show "board says degraded" "$(curl -s $B/ | grep -c 'Some systems are degraded')"
show "api says degraded" "$(curl -s $B/api/status | grep -c '"state":"degraded"')"

curl -s -b jar.txt -o editor2.html $B/admin
T=$(csrf < editor2.html)
show "open incident" "$(curl -s -b jar.txt -o /dev/null -w '%{http_code}' -X POST \
  --data-urlencode "csrf=$T" --data-urlencode "title=Checkout requests are timing out" \
  --data-urlencode "body=15% failures since 09:40 UTC. Investigating." $B/admin/incidents)"
show "board shows incident" "$(curl -s $B/ | grep -c 'Checkout requests are timing out')"
show "chart.svg" "$(curl -s -b jar.txt -o /dev/null -w '%{http_code} %{content_type} %{size_download}' $B/admin/chart.svg)"
show "report.pdf" "$(curl -s -b jar.txt -o /dev/null -w '%{http_code} %{size_download}' $B/admin/report.pdf)"
show "bad csrf" "$(curl -s -b jar.txt -o /dev/null -w '%{http_code}' -X POST -d 'csrf=deadbeef&state=down' $B/admin/services/1/state)"
show "unknown state" "$(curl -s -b jar.txt -o /dev/null -w '%{http_code}' -X POST -d "csrf=$T&state=exploded" $B/admin/services/1/state)"
show "add service" "$(curl -s -b jar.txt -o /dev/null -w '%{http_code}' -X POST -d "csrf=$T&name=Cache&slug=cache&description=Redis." $B/admin/services)"
show "api/services/cache" "$(curl -s -o /dev/null -w '%{http_code}' $B/api/services/cache)"

echo "metrics:"
curl -s $B/metrics | grep -v '^#' | sed 's/^/  /'
echo
echo "running at http://127.0.0.1:$PORT — $EMAIL / $PASSWORD"
