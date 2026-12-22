# Keel — notes for agents

Keel is a single-binary back office written in Blood (pre-alpha 0.0.19) on `pkg/http`, `pkg/sql`
and `sql.sqlite`.

## Loop

```sh
blood check                     # ~10 s warm; run before every commit
blood build keel.main -o build/keel
./build/keel --port 8080        # then curl it
```

`blood check` is the authority on syntax and service wiring: when it refuses something, the
message names the fix (`needs { sql.Db }`, a `.clone()`, a `move`). Read it before guessing.

## Laws this codebase follows

- **One product name.** `src/brand.blood` holds it; nothing else spells the name.
- **Money is `i64` cents**, quantities are `i64` thousandths, tax is basis points. Never floats.
- **Time is RFC 3339 UTC strings**, dates are `YYYY-MM-DD`; both sort lexicographically.
- **Every page is rendered server-side** with `http.HtmlBuf`, which escapes text: use `b.text()`
  for anything a person typed, `b.raw()` only for markup written here.
- **Every mutating admin request carries a CSRF token** tied to the session.
- **No secrets in the repository.** The session secret is generated on first boot into the store.
- Do not add a JavaScript framework, a bundler, or a dependency for something forty lines can do.

## The island

`island/view.blood` is a Blood UI app compiled to `wasm32` by `island/build.sh`, which then
rewrites `src/web/island_assets.blood` — a generated file, never edited by hand. The server
answers `/island/` with `island/page.html` and `/island/surface.wasm` with the bytes, behind a
strong ETag and `Cache-Control: public, no-cache`, so a rebuild invalidates it.

A `pkg/ui/web` module is loaded with **no imports**, so the island cannot query the store: it is
handed a starting snapshot and its own controls do the arithmetic. Do not try to give it a network
call — the host does not expose one.

## Land mines already paid for

- A correlated subquery in a `SELECT` list fails at decode time with a bare `tag-1` error. Use a
  second query or a join.
- `${row.field}` must be braced inside `sql"..."`; unbraced interpolation silently builds a literal.
- `std.text.push_byte` traps the whole process on a byte ≥ 128. Format with `std.fmt` instead.
- `http.call_req` drops a posted body unless the request carries an explicit `Content-Type`.
- A linear `BoundServer` cannot cross a `try`; `main` uses `http.serve_with`.
- `let mut` is gone, `usize` does not exist, `.push_str` is `Bytes`-only, and a `Vec` element
  cannot be mutated through a `for` binding — copy it out with `.get()` and `std.fmt` an
  `Option` by matching on it.
- `pkg/svg` has no text measurement, so text it emits is not laid out: the dashboard's chart
  positions labels itself and leaves `pkg/svg` to the shapes.
