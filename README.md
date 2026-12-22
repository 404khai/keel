# Keel

**A back office for a studio of one — invoicing, clients and an enquiry inbox — shipped as a single binary.**

Keel is one process with no runtime beside it: the HTTP server, the HTML, the stylesheet, the
PDF writer and the SQLite engine are all compiled in. Copy the binary to a box, start it, and the
store is one file next to it.

```
$ ./keel --port 8080
keel 0.1.0 listening on :8080
```

## What it does

- **Invoices.** Clients, line items with quantities and unit prices, tax in basis points, issue
  and due dates, draft → sent → paid. Every invoice has an unguessable share link a client can
  open, print, or download as a PDF that the server writes itself.
- **Clients.** Names, companies, addresses and a note, plus everything invoiced to them.
- **Enquiries.** The public contact form posts into the same store, so there is no third-party
  script and no export to fetch.
- **Ops that come free.** `/healthz`, Prometheus text at `/metrics`, and a landing page served
  from the same process.

## Build

Keel is written in [Blood](https://github.com/anomalyco/blood) (pre-alpha, 0.0.19). You need the
compiler and **clang 19 or newer** — the wasm and native emitters use IR that clang 18 rejects.

```sh
sh tools/install/install.sh --version 0.0.19     # once, from a Blood checkout
blood pkg fetch
blood check
blood build keel.main -o build/keel
./build/keel --port 8080
```

`PORT` and `--port` both set the port (default 8080). `KEEL_*` environment variables are read at
boot only; nothing secret is ever written into the repository.

## Layout

| Path | What lives there |
|---|---|
| `main.blood` | Entry point: opens the store, applies the schema, wires the layers, serves |
| `src/brand.blood` | The product name and copy, in one place — renaming the product is one edit |
| `src/db.blood` | Schema and migrations; times are RFC 3339 strings, money is integer cents |
| `src/web/site.blood` | Public pages: landing, enquiry form, health, metrics, shared invoices |
| `src/web/admin.blood` | The desk: dashboard, clients, invoices, enquiries |
| `src/web/auth.blood` | Sessions, signed cookies, login, CSRF |
| `src/web/page.blood` | Document scaffolding and the app rail |
| `src/web/assets.blood` | The stylesheet, served at `/assets/keel.css` |
| `src/web/fmt.blood` | Money, quantity and date formatting |
| `src/pdfout.blood` | A small PDF 1.4 writer — no library, no dependency |
| `src/invoice.blood` | Invoice totals and the document model |

## Honest notes

- **TLS and cryptography in the Blood standard library are unaudited pre-alpha.** Run Keel behind
  a reverse proxy you trust for anything public, and treat the built-in TLS as experimental.
- The store is SQLite through `bsqlite`; back it up by copying `keel.db` while the process is
  stopped, or with `sqlite3 keel.db ".backup out.db"`.
- Blood has no stability guarantee before 1.0. Pin the seed compiler version in CI.
