# Keel

**A platform for back-office web apps that compile to one binary — with two apps on it to prove it.**

A Keel app is one process with nothing beside it: the HTTP server, every page, the stylesheet, the
PDF writer and the SQLite engine are compiled in. Copy the binary onto a box, start it, and the
store is one file next to it. `platform/` is reusable; `apps/desk` and `examples/status` are two
products built on it that share no other code.

```sh
git clone https://github.com/anomalyco/blood && cd blood
sh tools/install/install.sh --version 0.0.19 && export PATH="$HOME/.blood/bin:$PATH"
git clone https://github.com/404khai/keel && cd keel
blood build keel.main -o build/keel && ./build/keel --port 8080
```

That is the whole install. Five commands, no container, no Node, no `npm`, no runtime to patch. On
the first boot it prints the account it made for you — sign in at `/admin`.

![The desk](docs/dashboard.png)

The dashboard's pipeline panel is not HTML: it is a Blood UI application compiled to WebAssembly by
the same compiler, embedded in the binary, served at `/island/surface.wasm` behind an ETag and
mounted in a frame at `/island/`.

## The two apps

| | `apps/desk` — Keel | `examples/status` — Signal |
|---|---|---|
| What it is | Invoicing, clients and an enquiry inbox for a studio of one | A public status page with an editor behind one password |
| Pages | Landing, share-link invoice, dashboard, clients, invoices, enquiries, settings | Status board, incident history, JSON API, editor |
| Documents | A4 invoice PDF, SVG/PNG chart | One-page status report PDF, incidents chart |
| Writes | Full CRUD behind sessions and CSRF | Service states and incidents, behind the same |
| Size | 7.3 MB | 6.2 MB |

```sh
blood build status.main -o build/signal && ./build/signal --port 8080   # the second app
scripts/new-app.sh ledger                                            # a third, from the same layer
```

The second app, on the same platform, with nothing in common but `platform/`:

![The status board](docs/board.png)

## What the platform gives an app

Everything below is `platform/` — an app that knows nothing about invoices or status pages gets it
by providing a config and a route table:

| Piece | Where | What it does |
|---|---|---|
| Boot | `platform/src/boot.blood` | `--port`/`PORT`, store path, migrations, first-run account banner, serve |
| Store | `platform/src/db.blood` | Named migration steps applied once, settings, RFC 3339 time, date math |
| Sessions | `platform/src/session.blood` | Argon2id digests, signed cookie in the store's own secret, CSRF, expiry sweep |
| HTTP | `platform/src/web.blood` | Redirects, typed responses, form/query/param readers, downloads |
| Views | `platform/src/view.blood` | Document shell, fields, tables, badges, stat tiles, a finished error page |
| Documents | `platform/src/pdf.blood` | A PDF 1.4 writer: text, rules, boxes, xref — no dependency |
| Charts | `platform/src/chart.blood` | Bars as SVG, and as PNG through `pkg/svg` + `pkg/image` |
| Metrics | `platform/src/metrics.blood` | Prometheus text from labelled samples, `/healthz` from booleans |
| Logs | `platform/src/log.blood` | One JSON line per request on stdout, plus `X-Request-Id` |
| JSON | `platform/src/json.blood` | An object builder that escapes, and the response to go with it |
| Island | `platform/src/island.blood` | A wasm module and its modules, with a strong ETag and a 304 |
| Format | `platform/src/fmt.blood` | Money from cents, quantities from thousandths, dates, parsers |

The seam, in full, is four things an app writes: `brand.blood` (its name, store, cookie and
environment variables), `db.blood` (its own migration steps), `store.blood` (its own queries) and
`web/app.blood` (its route table). [docs/extending.md](docs/extending.md) is the four diffs you
need — a route, a table, a page, a PDF — plus how to start a new app.

## Why one binary

The same rows are rendered twice — as HTML for the share link and as a PDF for the client's files —
by two renderers reading the same structs, so the page a client prints and the document they
download cannot disagree about a number.

| Piece | How it is done |
|---|---|
| HTTP | `pkg/http` from the Blood monorepo, one reactor thread per process |
| Store | SQLite through `pkg/sql` + `sql.sqlite`; money is `i64` cents, time is RFC 3339 strings |
| Pages | Server-rendered with `http.HtmlBuf`; one hand-written stylesheet, no framework, no bundler |
| PDF | `platform/src/pdf.blood`, a ~200-line PDF 1.4 emitter with Helvetica text and WinAnsi escapes |
| Passwords | Argon2id digests, per-user salt, constant-time comparison |
| Sessions | Random ids in `Set-Cookie`, signed with keyed BLAKE3 under a secret generated into the store |
| CSRF | A per-session token in every mutating form, compared in constant time |

The invoice a client sees, as HTML and as the PDF written by the same process:

| HTML | PDF |
|---|---|
| ![Invoice page](docs/invoice.png) | ![Invoice PDF](docs/invoice-pdf.png) |

## Build

Keel is written in [Blood](https://github.com/anomalyco/blood) (pre-alpha, seed 0.0.19). You need
the compiler and **clang 19 or newer** — the emitter writes IR that clang 16–18 reject.

```sh
blood pkg fetch
blood check            # every workspace member
blood test             # 29 tests: store, arithmetic, sessions, HTTP through the real router
blood build keel.main -o build/keel
blood build status.main -o build/signal
```

Ubuntu, when the image ships clang 18:

```sh
curl -fsSL https://apt.llvm.org/llvm-snapshot.gpg.key | sudo gpg --dearmor -o /usr/share/keyrings/apt-llvm.gpg
echo "deb [signed-by=/usr/share/keyrings/apt-llvm.gpg] https://apt.llvm.org/noble/ llvm-toolchain-noble-23 main" | sudo tee /etc/apt/sources.list.d/apt-llvm-23.list
sudo apt-get update && sudo apt-get install -y clang-23 lld-23 libclang-rt-23-dev
sudo ln -sf /usr/lib/llvm-23/bin/clang /usr/local/bin/clang
sudo ln -sf /usr/lib/llvm-23/bin/wasm-ld /usr/local/bin/wasm-ld
```

## Run

| Setting | Effect |
|---|---|
| `--port N`, `PORT` | Listen port (default `8080`) |
| `KEEL_ADMIN_EMAIL` / `KEEL_ADMIN_PASSWORD` | The first administrator on a fresh store (password ≥ 8 characters) |
| `KEEL_INSECURE_COOKIES=1` | Drop `Secure` from the session cookie, for plain HTTP on a LAN |
| `SIGNAL_ADMIN_*`, `SIGNAL_INSECURE_COOKIES` | The same three, for the status app |

The store is `./keel.db` (`./signal.db`). Nothing secret is in the repository: the session secret is
generated on first boot and kept in the store, and passwords are only ever stored as Argon2id
digests.

## Check it yourself

```sh
scripts/e2e-keel.sh      # every route of the desk over HTTP, with a session and a share link
scripts/e2e-status.sh    # the board, the API, the PDF, and the editor's gates
scripts/load.py 8080 /healthz --conc 8 --seconds 3
```

Both scripts start their own server on a fresh store and leave it running so you can click around.

## The Wasm island

`apps/desk/island/view.blood` is a real Blood UI application: compiled to `wasm32` and embedded in
the binary as bytes, then mounted by `island/page.html` inside an iframe at `/island/`. Its
controls (splitting a paid figure across the pipeline, toggling amounts) run in the browser; the
figures it starts from are a snapshot of a typical studio, because a `pkg/ui/web` module is loaded
with no imports and so cannot read the store. The panel says as much on its face.

Rebuild it after editing `island/view.blood`:

```sh
BLOOD=/path/to/blood apps/desk/island/build.sh   # compiles, then rewrites src/web/island_assets.blood
blood build keel.main -o build/keel
```

`island/out/` is a build artefact and stays out of the repository.

## Measured

One process, loopback, keep-alive, eight concurrent clients, three seconds, measured with the
`scripts/load.py` in this repository. The plain routes are bounded by the Python client at about
26,000 req/s, so read those rows as "at least"; the SQL and document routes are the server's own
numbers.

| Desk route | Requests/s | p50 | p95 |
|---|---|---|---|
| `GET /healthz` | 26,258 | 0.28 ms | 0.43 ms |
| `GET /` (landing page) | 25,910 | 0.27 ms | 0.44 ms |
| `GET /island/` (the Wasm page) | 26,352 | 0.26 ms | 0.51 ms |
| `GET /admin` (signed in, aggregate queries, chart, 7 kB of HTML) | 5,985 | 1.38 ms | 2.19 ms |
| `GET /admin/invoices/1/pdf` (a PDF built per request) | 7,455 | 1.06 ms | 1.81 ms |
| `GET /admin/chart.png` (SVG rendered to a PNG per request) | 359 | 23.1 ms | 33.2 ms |

| Status route | Requests/s | p50 | p95 |
|---|---|---|---|
| `GET /` (board with four services and their strips) | 6,925 | 1.09 ms | 2.06 ms |
| `GET /api/status` (JSON for every service) | 4,852 | 1.60 ms | 3.03 ms |
| `GET /report.pdf` (a page laid out and serialised per request) | 6,072 | 1.37 ms | 2.19 ms |
| `GET /history` | 21,133 | 0.36 ms | 0.62 ms |

Cold start to the first 200 is 43 ms for the desk and 22 ms for the status app. The desk binary is
7.3 MB and the status binary 6.2 MB.

## Deploy

**On one box**, with TLS terminated in front because Blood's own TLS is unaudited pre-alpha:
[deploy/README.md](deploy/README.md) is the one page you need, and
[deploy/Caddyfile](deploy/Caddyfile) is a configuration proven to proxy every route — including
cookie login, the PDF and the wasm module — over HTTPS. The systemd unit is `deploy/keel.service`.

**Docker**, if you want one: the binary links only `libc` and `libm`, so the image is Debian's slim
base plus the one file — 127 MB, nothing installed, nothing to patch but the binary.

```sh
docker build -t keel .
docker run -p 8080:8080 -v keel-data:/data -e KEEL_ADMIN_PASSWORD='…' keel
```

## Layout

| Path | What lives there |
|---|---|
| `platform/src/` | The app-agnostic layer: boot, store, sessions, HTTP, views, PDF, charts, metrics, logs, JSON |
| `apps/desk/src/brand.blood` | The product's name and the names it answers to — renaming is one file |
| `apps/desk/src/db.blood` | The desk's own schema, as named migration steps |
| `apps/desk/src/store.blood` | Every query the desk runs |
| `apps/desk/src/invoice.blood` | Status and the arithmetic a client reads (line totals, tax, overdue) |
| `apps/desk/src/web/app.blood` | The desk's route table and nothing else |
| `apps/desk/src/web/*.blood` | Dashboard, clients, invoices, enquiries, settings, the invoice document |
| `apps/desk/src/web/island_assets.blood` | The island, embedded — generated by `island/build.sh`, do not edit |
| `examples/status/src/` | The second app: services, states, incidents, a public API and a report |
| `scripts/` | `e2e-keel.sh`, `e2e-status.sh`, `load.py`, `new-app.sh` |
| `deploy/` | The systemd unit, the Caddyfile and the deploy note |

## License

MIT — see [LICENSE](LICENSE).

## Honest notes

- **Blood is pre-alpha.** Pin the seed compiler version; syntax and the standard library move.
- **TLS and cryptography in the Blood standard library are unaudited.** Run a Keel app behind a
  proxy you trust (see `deploy/`). The session signing key is keyed BLAKE3 from `std.crypto`, and
  password hashing is Argon2id from `std.crypto.argon2` with 12 MiB and three passes.
- **The PDF writer and the Prometheus text are ours**, not `pkg/pdf` (which is a reader) or
  `pkg/otel`. Both are small and covered by the e2e scripts.
- **One administrator, one writer.** These are single-tenant apps for a small team: no roles, no
  invitations, no audit log; SQLite takes one writer. Back up by copying the `.db` file.
- **Not static, exactly**: `ldd` shows only `libc` and `libm`, and it needs glibc ≥ 2.38, which is
  why the image is trixie-slim rather than scratch.
- Prices are integer cents and quantities thousandths, so nothing rounds twice: a line rounds once,
  the tax rounds once.
