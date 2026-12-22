# Deploying a Keel-shaped app on one box

Both binaries in this repository are the same shape: one file, no runtime, a SQLite store beside
it. Nothing here needs a container, and none of it needs Node.

## 1. The binary

```sh
blood build keel.main -o build/keel      # or: blood build status.main -o build/signal
scp build/keel studio:/opt/keel/keel
```

It links `libc` and `libm` and needs glibc 2.38 or newer (the CI and the Dockerfile build on
Debian trixie for that reason). `ldd` on it lists nothing else.

## 2. The service

`deploy/keel.service` is a hardened systemd unit: its own user, a read-only root, one writable
directory for the store, and no capabilities beyond `AF_INET` binding.

```sh
sudo useradd --system --home /var/lib/keel --shell /usr/sbin/nologin keel
sudo install -d -o keel -g keel /var/lib/keel /opt/keel
sudo install -o keel -g keel -m 0755 build/keel /opt/keel/keel
sudo install -m 0644 deploy/keel.service /etc/systemd/system/keel.service
sudo systemctl daemon-reload && sudo systemctl enable --now keel
```

First boot prints the one-time administrator password to the journal:

```sh
sudo journalctl -u keel -n 20 | grep -A3 "made an account"
```

Set `KEEL_ADMIN_EMAIL` / `KEEL_ADMIN_PASSWORD` (and `KEEL_INSECURE_COOKIES`, see below) in a
`EnvironmentFile` at `/etc/keel/keel.env`, `chmod 0600`, owned by root.

## 3. TLS in front

The binary speaks plain HTTP on purpose: **Blood's TLS and cryptography are pre-alpha and
unaudited**, so a terminator you already trust does that job. `deploy/Caddyfile` is a proven
configuration — Caddy 2.11.9, proxying to `127.0.0.1:8080`:

```sh
sudo apt-get install -y caddy          # or the release tarball; 2.11 or newer
sudo cp deploy/Caddyfile /etc/caddy/Caddyfile
sudo systemctl reload caddy
```

For a real domain, two lines change in that file: the site address becomes
`https://your.host {` and `tls internal` becomes `tls you@example.com` (ACME). Delete
`auto_https disable_redirects` so Caddy owns `:80 → :443`, and uncomment the HSTS block.

Verified through Caddy on loopback, over HTTPS: `/` 200, `/healthz` 200, `POST /login` 303 with a
`Secure` cookie that `/admin` then accepts (200), the invoice PDF 200 `application/pdf`, the island's
`surface.wasm` 200 `application/wasm` byte-identical to the direct response, and `X-Request-Id`
reaching the client. **`KEEL_INSECURE_COOKIES` is not needed behind a TLS proxy** — with it unset the
cookie carries `Secure` and works; it exists only for a plain-HTTP box on a LAN.

Nothing in the app reads `X-Forwarded-*`, and no page emits an absolute URL, so a proxy that
rewrites `Host` still works: session and CSRF are bound to the cookie alone.

## 4. The container, if you want one

```sh
docker build -t keel .                                  # 127 MB: trixie-slim + the binary
docker run -p 8080:8080 -v keel-data:/data -e KEEL_ADMIN_PASSWORD='…' keel
```

The image copies `build/keel` and nothing else, which is what `.dockerignore` keeps the context to.

## 5. What to watch

- `/healthz` — `200 ok` when the store answers.
- `/metrics` — Prometheus text; `keel_build_info` tells you which binary is running.
- stdout — one JSON line per request (`{"t","id","m","p","s","us"}`), with the same id in the
  response's `X-Request-Id`, so a user's report names its own log line.
- **Backups.** Stop the service and copy `keel.db`, or `sqlite3 keel.db ".backup out.db"` while it
  runs. There is no other state.
