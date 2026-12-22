# Keel

**A back office for a studio of one — invoicing, clients and an enquiry inbox — shipped as a single binary.**

Keel is one process with nothing beside it: the HTTP server, every page, the stylesheet, the PDF
writer and the SQLite engine are compiled in. Copy the binary onto a box, start it, and the store
is one file next to it.

```
$ ./keel --port 8080

  The desk is new, so it made an account:
    email    admin@localhost
    password 4f1c9f3a2b7de0c15a

keel 0.1.0 listening on :8080
  store  ./keel.db (sqlite)
  0 dependencies, 0 child processes
  bound  0.0.0.0:8080
```

![The public site](docs/landing.png)

## What it does

- **Invoices.** A client, up to eight lines with quantities and unit prices, tax in basis points,
  issue and due dates, and draft → sent → paid. Every invoice has an unguessable share link a
  client can open, print, or download as a PDF that the server writes itself.
- **Clients.** Names, companies, addresses, a note, and every invoice written for them.
- **Enquiries.** The public contact form posts into the same store, so there is no third-party
  script and no export to fetch. The inbox exports as CSV.
- **Ops that come free.** `/healthz`, Prometheus text at `/metrics`, one JSON line per request on
  stdout, an `X-Request-Id` on every response, `robots.txt`, and a landing page served by the same
  process.
- **A chart, from the same rows.** The dashboard draws invoiced-by-month as SVG for the page and as
  a PNG for whoever wants a picture of it, both from one query.

![The desk](docs/dashboard.png)

The dashboard's pipeline panel is not HTML: it is a small application compiled to WebAssembly by
the same compiler from the Blood UI package, served from the binary and mounted in an iframe at
`/island/`.

## Why one binary

The same rows are rendered twice — as HTML for the share link and as a PDF for the client's
files — by two renderers reading the same structs, so the page a client prints and the document
they download cannot disagree about a number.

| Piece | How it is done |
|---|---|
| HTTP | `pkg/http` from the Blood monorepo, one reactor thread per process |
| Store | SQLite through `pkg/sql` + `sql.sqlite`; money is `i64` cents, time is RFC 3339 strings |
| Pages | Server-rendered with `http.HtmlBuf`; one hand-written stylesheet, no framework, no bundler |
| PDF | `src/pdfout.blood`, a ~300-line PDF 1.4 emitter with Helvetica text, rules and rules-only layout |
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
git clone https://github.com/anomalyco/blood && cd blood
sh tools/install/install.sh --version 0.0.19          # puts blood in ~/.blood/bin
export PATH="$HOME/.blood/bin:$PATH"                  # and clang-23 in front of clang, see below

git clone https://github.com/404khai/keel && cd keel
blood pkg fetch
blood check
blood test
blood build keel.main -o build/keel
./build/keel --port 8080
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
| `KEEL_ADMIN_EMAIL` | Email for the first administrator on a fresh store |
| `KEEL_ADMIN_PASSWORD` | Password for it (at least 8 characters) |
| `KEEL_INSECURE_COOKIES=1` | Drop `Secure` from the session cookie, for plain-HTTP on a LAN |

The store is `./keel.db`. Nothing secret is in the repository: the session secret is generated on
first boot and kept in the store, and passwords are only ever stored as Argon2id digests.

## Deploy

**systemd.** `deploy/keel.service` runs the binary from `/opt/keel` as its own user with the store
in `/var/lib/keel`; copy the unit, adjust the paths, `systemctl enable --now keel`.

**Docker.** The binary links only `libc` and `libm`, so the image is Debian's slim base plus the
one binary — 125 MB, with no package installed and nothing to patch but the binary:

```sh
docker build -t keel .
docker run -p 8080:8080 -v keel-data:/data -e KEEL_ADMIN_PASSWORD='…' keel
```

**Behind a proxy.** Keel speaks plain HTTP; terminate TLS at Caddy, nginx or your load balancer and
forward to `127.0.0.1:8080`. Blood's own TLS and cryptography are pre-alpha and unaudited, so the
binary deliberately does not serve HTTPS itself.

## Layout

| Path | What lives there |
|---|---|
| `src/main.blood` | Entry point: opens the store, applies the schema, prints the first-run account, serves |
| `src/brand.blood` | The product name and copy, in one place — renaming the product is one edit |
| `src/db.blood` | Schema and migrations |
| `src/store.blood` | Every query: clients, invoices, lines, leads, counts |
| `src/invoice.blood` | Status and the arithmetic a client reads (line totals, tax, overdue) |
| `src/pdfout.blood` | The PDF 1.4 writer |
| `src/web/app.blood` | One route table for the public site and the desk |
| `src/web/auth.blood` | Passwords, sessions, CSRF |
| `src/web/site.blood` | Landing page, enquiry form, health, metrics, shared invoices |
| `src/web/desk*.blood` | Dashboard, clients, invoices, enquiries, studio settings |
| `src/web/document.blood` | One invoice rendered as HTML and as PDF from the same rows |
| `src/web/assets.blood` | The stylesheet, served at `/assets/keel.css` |
| `src/web/chart.blood` | The invoiced-by-month chart: SVG for the page, PNG for downloading |
| `src/web/island.blood` | Serves the Wasm island's page and its `.wasm`, with a strong ETag |
| `src/web/island_assets.blood` | The island, embedded — generated by `island/build.sh`, do not edit |
| `src/web/log.blood` | The JSON access log and the request id |
| `src/*_tests.blood`, `src/web/app_tests.blood` | Store, arithmetic, formatting, session and routing tests |

## The Wasm island

The pipeline panel is a real Blood UI application: `island/view.blood` is compiled to
`wasm32` and embedded in the binary as bytes, then mounted by `island/page.html` inside an
iframe at `/island/`. Its controls (splitting a paid figure across the pipeline, toggling
amounts) run in the browser; the figures it starts from are a snapshot of a typical studio,
because a `pkg/ui/web` module is loaded with no imports and so cannot read the store. The panel
says as much on its face.

Rebuild it after editing `island/view.blood`:

```sh
BLOOD=/path/to/blood island/build.sh      # compiles, then rewrites src/web/island_assets.blood
blood build keel.main -o build/keel
```

`island/out/` is a build artefact and stays out of the repository.

## Measured

One process, loopback, keep-alive, eight concurrent clients, three seconds, measured with `hey`:

| Route | Requests/s | p50 | p95 |
|---|---|---|---|
| `GET /healthz` | 45,615 | 0.2 ms | 0.3 ms |
| `GET /` (landing page) | 62,210 | 0.1 ms | 0.2 ms |
| `GET /island/` (the Wasm page) | 70,470 | 0.1 ms | 0.2 ms |
| `GET /admin` (signed in, four aggregate queries, chart, 7 kB of HTML) | 4,218 | 1.7 ms | 3.2 ms |
| `GET /admin/invoices/1/pdf` (a PDF built per request) | 6,551 | 1.0 ms | 2.1 ms |

Cold start to the first 200 is about 43 ms, and the binary is 7.0 MB.

## License

MIT — see [LICENSE](LICENSE).

## Honest notes

- **Blood is pre-alpha.** Pin the seed compiler version; syntax and the standard library move.
- **TLS and cryptography in the Blood standard library are unaudited.** Run Keel behind a proxy
  you trust. The session signing key is keyed BLAKE3 from `std.crypto`, and password hashing is
  Argon2id from `std.crypto.argon2` with 12 MiB and three passes.
- **One administrator.** Keel is built for a studio of one: there are no roles, invitations or
  audit log.
- **SQLite, single writer.** That is the point at this size; back up by copying `keel.db` while the
  process is stopped, or with `sqlite3 keel.db ".backup out.db"`.
- Prices are integer cents and quantities thousandths, so nothing rounds twice: a line rounds once,
  the tax rounds once.
