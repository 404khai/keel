#!/bin/sh
# End-to-end over HTTP against a freshly built desk binary: every route, in the order a person
# would touch them, with a session, a CSRF token and a share link.
#
#   scripts/e2e-keel.sh              # builds nothing; needs build/keel
#   PORT=9000 scripts/e2e-keel.sh    # somewhere else
#
# It starts its own server on a fresh store, and leaves it running so you can click around:
#   http://127.0.0.1:$PORT  me@studio.test / correct-horse-battery
set -e

PORT=${PORT:-8072}
BIN=${BIN:-build/keel}
DIR=${DIR:-/tmp/keel-e2e}
EMAIL=me@studio.test
PASSWORD=correct-horse-battery

if [ ! -x "$BIN" ]; then
  echo "no binary at $BIN — run: blood build keel.main -o build/keel" >&2
  exit 1
fi

rm -rf "$DIR" && mkdir -p "$DIR" && cp "$BIN" "$DIR/keel"
cd "$DIR"
TODAY=$(date +%F)
DUE=$(date -d '+30 days' +%F)

setsid env KEEL_INSECURE_COOKIES=1 KEEL_ADMIN_EMAIL="$EMAIL" KEEL_ADMIN_PASSWORD="$PASSWORD" \
  ./keel --port "$PORT" > server.log 2>&1 < /dev/null &
for _ in $(seq 1 40); do
  curl -fsS "http://127.0.0.1:$PORT/healthz" > /dev/null 2>&1 && break
  sleep 0.25
done

if grep -q "could not serve" server.log; then
  echo "port $PORT is taken, or the server could not bind it; pick another with PORT=..." >&2
  exit 1
fi

B=http://127.0.0.1:$PORT
csrf() { curl -s -b jar.txt -c jar.txt "$B$1" | grep -o 'name="csrf" value="[a-f0-9]*"' | head -1 | sed 's/.*value="//; s/"//'; }
show() { printf '%-28s %s\n' "$1" "$2"; }

show "healthz" "$(curl -s -o /dev/null -w '%{http_code}' $B/healthz)"
show "landing" "$(curl -s -o /dev/null -w '%{http_code}' $B/)"
show "stylesheet" "$(curl -s -o /dev/null -w '%{http_code} %{size_download}' $B/assets/keel.css)"
show "contact form" "$(curl -s -o /dev/null -w '%{http_code}' $B/contact)"
show "login" "$(curl -s -c jar.txt -o /dev/null -w '%{http_code}' -X POST -d "email=$EMAIL&password=$PASSWORD" $B/login)"
show "dashboard" "$(curl -s -b jar.txt -o /dev/null -w '%{http_code}' $B/admin)"
show "anonymous dashboard" "$(curl -s -o /dev/null -w '%{http_code}' $B/admin)"

T=$(csrf /admin/clients/new)
show "create client" "$(curl -s -b jar.txt -c jar.txt -o /dev/null -w '%{http_code}' -X POST --data-urlencode "csrf=$T" \
  -d 'name=Ada Lovelace&company=Analytical Engines&email=ada@example.com&address=12 Baker Street%0ALondon&notes=Ships in March' $B/admin/clients)"

T=$(csrf /admin/invoices/new)
show "create invoice" "$(curl -s -b jar.txt -c jar.txt -o /dev/null -w '%{http_code}' -X POST --data-urlencode "csrf=$T" \
  -d "client_id=1&number=2026-0001&issued_on=$TODAY&due_on=$DUE&currency=USD&tax=8.25&notes=Thanks for the work.&desc_1=Brand identity&qty_1=1&price_1=4500.00&desc_2=Site design&qty_2=2.5&price_2=1200" $B/admin/invoices)"
T=$(csrf /admin/invoices/new)
curl -s -b jar.txt -c jar.txt -o /dev/null -X POST --data-urlencode "csrf=$T" \
  -d "client_id=1&number=2026-0002&issued_on=2026-10-14&due_on=2026-11-13&currency=USD&tax=0&notes=&desc_1=Retainer, October&qty_1=1&price_1=3000.00" $B/admin/invoices

show "invoice page" "$(curl -s -b jar.txt -o inv.html -w '%{http_code}' $B/admin/invoices/1)"
show "invoice pdf" "$(curl -s -b jar.txt -o inv.pdf -w '%{http_code} %{size_download}' $B/admin/invoices/1/pdf)"
show "chart.svg" "$(curl -s -b jar.txt -o chart.svg -w '%{http_code} %{size_download}' $B/admin/chart.svg)"
show "chart.png" "$(curl -s -b jar.txt -o chart.png -w '%{http_code} %{size_download}' $B/admin/chart.png)"
show "status change" "$(T=$(csrf /admin/invoices/1); curl -s -b jar.txt -o /dev/null -w '%{http_code}' -X POST --data-urlencode "csrf=$T" -d 'status=sent' $B/admin/invoices/1/status)"
show "bad csrf" "$(curl -s -b jar.txt -o /dev/null -w '%{http_code}' -X POST -d 'csrf=deadbeef&status=paid' $B/admin/invoices/1/status)"

show "enquiry" "$(curl -s -o /dev/null -w '%{http_code}' -X POST --data-urlencode 'name=Grace Hopper' --data-urlencode 'email=grace@example.com' \
  --data-urlencode 'message=We need a site and an invoice system.' --data-urlencode 'company_site=' $B/contact)"
show "enquiry honeypot" "$(curl -s -L -o /dev/null -w '%{http_code}' -X POST --data-urlencode 'name=Bot' --data-urlencode 'email=bot@example.com' \
  --data-urlencode 'message=spam' --data-urlencode 'company_site=http%3A%2F%2Fspam' $B/contact)"
show "leads page" "$(curl -s -b jar.txt -o leads.html -w '%{http_code}' $B/admin/leads)"
show "leads.csv" "$(curl -s -b jar.txt -o leads.csv -w '%{http_code} %{size_download}' $B/admin/leads.csv)"

TOKEN=$(grep -o '/invoice/[a-f0-9]\{24\}' inv.html | head -1 | sed 's|/invoice/||')
show "share link" "$(curl -s -o pub.html -w '%{http_code}' $B/invoice/$TOKEN)"
show "share pdf" "$(curl -s -o pub.pdf -w '%{http_code} %{size_download}' $B/invoice/$TOKEN/pdf)"

show "settings" "$(curl -s -b jar.txt -o /dev/null -w '%{http_code}' $B/admin/settings)"
show "island page" "$(curl -s -o /dev/null -w '%{http_code}' $B/island/)"
show "island wasm" "$(curl -s -o is.wasm -w '%{http_code} %{content_type} %{size_download}' $B/island/surface.wasm)"
show "island 304" "$(curl -s -o /dev/null -w '%{http_code}' -H "If-None-Match: $(curl -s -D - -o /dev/null $B/island/surface.wasm | grep -i etag | sed 's/ETag: //; s/\r//')" $B/island/surface.wasm)"

echo "metrics:"
curl -s $B/metrics | grep -v '^#' | sed 's/^/  /'
echo "access log (last 3 lines):"
tail -3 server.log | sed 's/^/  /'
echo
echo "running at http://127.0.0.1:$PORT — $EMAIL / $PASSWORD"
