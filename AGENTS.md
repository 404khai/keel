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
