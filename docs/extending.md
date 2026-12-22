# Adding to an app

Four things you will do in the first hour, each as a real diff against this repository. The app is
`apps/desk`; `platform/` is what you are standing on and you should not need to change it.

## A route

Routes are declared once, with a number, and answered once. To add `GET /admin/ledger`:

```diff
--- a/apps/desk/src/web/app.blood
+++ b/apps/desk/src/web/app.blood
         b.add_endpoint(http.get_route("/admin/chart.png"), 75u32)?
+        b.add_endpoint(http.get_route("/admin/ledger"), 76u32)?
         b.add_endpoint(http.get_route("/admin/invoices/{id}/edit"), 71u32)?
```

```diff
+++ b/apps/desk/src/web/app.blood
         75u32 => keel.web.desk.chart_png(),
+        76u32 => keel.web.desk.ledger(session),
         72u32 => match platform.web.param_id(req, 0u64) {
```

Ids below `DESK_FIRST` (50) are public and see no session; from 50 up the platform's session gate
and CSRF check have already run, so `desk()` hands you a `Session` and you may assume the form was
signed. A path segment arrives through `platform.web.param(req, 0u64)` or, for row ids,
`platform.web.param_id(req, 0u64)` which refuses anything that is not a small positive integer.

## A table

A migration is a name and SQL, applied once. Add the step, then the queries beside the others:

```diff
+++ b/apps/desk/src/db.blood
+const SCHEMA_V2: str = r###"
+CREATE TABLE IF NOT EXISTS tags(
+    id INTEGER PRIMARY KEY AUTOINCREMENT,
+    client_id INTEGER NOT NULL,
+    label TEXT NOT NULL
+);
+"###
 
 pub fn migrations() -> Vec<platform.db.Migration> {
-    [platform.db.Migration { name: "desk/1", sql: SCHEMA_V1 }]
+    [
+        platform.db.Migration { name: "desk/1", sql: SCHEMA_V1 },
+        platform.db.Migration { name: "desk/2", sql: SCHEMA_V2 },
+    ]
 }
```

```diff
+++ b/apps/desk/src/store.blood
+@derive(sql.Row)
+pub struct TagRow {
+    pub id: i64,
+    pub client_id: i64,
+    pub label: str,
+}
+
+pub fn tags_for(client_id: i64) -> Vec<TagRow> needs { sql.Db } fails { sql.Error } {
+    sql"SELECT id, client_id, label FROM tags WHERE client_id = $client_id ORDER BY label".query_as<TagRow>()?
+}
```

Never edit a migration that has shipped: add `desk/2`. The table `schema_migrations` holds the
names already applied, and `blood test` runs the whole list against an in-memory store every time.

## A page

Open the shell, write markup, close it. Every typed string goes through `b.text`, which escapes.

```blood
pub fn ledger(session: platform.session.Session, flash: str) -> http.Response needs { sql.Db, std.sys.Clock, std.sys.Random, std.sys.Env } {
    let rows: Vec<keel.store.InvoiceSummary> = keel.store.invoices_all() catch {
        _ => return keel.web.ui.fault("The store could not be read."),
    }
    let b: http.HtmlBuf = http.HtmlBuf.with_capacity(4096u64 + rows.len() * 160u64)
    keel.web.ui.shell_open(mut b, "Ledger", "dashboard", session)
    platform.view.page_head(mut b, "Ledger", "${rows.len()} invoices, oldest first.")
    b.raw("<a class=\"btn primary\" href=\"/admin/invoices/new\">New invoice</a>")
    platform.view.page_head_end(mut b)
    platform.view.notice(mut b, flash, true)
    platform.view.table_open(mut b, ["Number", "Client", "Total"])
    for row in rows {
        platform.view.row_open(mut b)
        platform.view.cell(mut b, row.number.clone())
        platform.view.cell(mut b, row.client_name.clone())
        platform.view.cell(mut b, platform.fmt.money_with(row.subtotal, row.currency.clone()))
        platform.view.row_end(mut b)
    }
    platform.view.table_close(mut b)
    keel.web.ui.shell_close(mut b, session)
    http.Response.html(200u16, b.finish())
}
```

A form page adds `platform.view.csrf_field(mut b, session.csrf)` as its first field and posts to a
route the platform has already gated; a refused post re-renders the same page with a message above
the fields (`platform.view.notice(mut b, "A client needs a name.", false)`).

## A PDF

`platform.pdf` is a page in points: text, rules, boxes. `platform.pdf.document` serialises it with
an xref table, so `platform.web.pdf(bytes)` is the whole route.

```blood
let c: platform.pdf.Canvas = platform.pdf.canvas()
platform.pdf.fill_color(mut c, 20u8, 22u8, 26u8)
platform.pdf.text(mut c, 56.0, 772.0, 22.0, true, "Ledger")
platform.pdf.fill_color(mut c, 111u8, 106u8, 97u8)
platform.pdf.text(mut c, 56.0, 754.0, 10.0, false, "Generated ${platform.fmt.pretty_stamp(platform.db.now())}")
platform.pdf.rule(mut c, 56.0, 742.0, 539.0, 742.0, 0.8)
let y: f64 = 716.0
for row in rows {
    platform.pdf.text(mut c, 56.0, y, 11.0, false, platform.web.excerpt(row.number.clone(), 40u64))
    platform.pdf.text_right(mut c, 539.0, y, 11.0, false, platform.fmt.money_with(row.subtotal, row.currency.clone()))
    y -= 18.0
}
platform.web.pdf(platform.pdf.document(c))
```

`examples/status/src/web/report.blood` draws a whole report this way in about eighty lines, and
`apps/desk/src/web/document.blood` draws the invoice both apps' owners print.

## JSON

`platform.json` escapes; you do not.

```blood
let doc: platform.json.Object = platform.json.object()
platform.json.put(mut doc, "status", "operational")
platform.json.put_num(mut doc, "invoices", 12i64)
platform.json.put_raw(mut doc, "tags", platform.json.array(items))
platform.json.text(200u16, platform.json.finish(doc))
```

## A whole new app

```sh
scripts/new-app.sh ledger          # copies examples/status, renames it, builds it
```

Then change `apps/ledger/src/brand.blood` (name, store, cookie, environment variables) and delete
the parts of the example you do not want. Both apps are under 7 MB and build with one command each.
