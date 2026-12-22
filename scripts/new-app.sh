#!/bin/sh
# Start a third app from the status example: copy it, rename it, and prove it builds.
#
#   scripts/new-app.sh ledger          # -> apps/ledger, package "ledger", binary build/ledger
#   scripts/new-app.sh ledger --keep   # leave it in the tree even if the build fails
#
# What it copies is `examples/status`: a working product built only on `platform` (a public page,
# a JSON API, a PDF report, sessions and a CSRF-guarded editor). Everything specific to that
# product lives in its brand.blood and its own src/, so this script renames the product by
# rewriting the package name, the entry point and the brand constants — nothing else.
set -e

NAME=${1:-}
if [ -z "$NAME" ]; then
  echo "usage: scripts/new-app.sh <name>" >&2
  exit 1
fi
case "$NAME" in
  *[!a-z0-9_]*) echo "a package name is lowercase letters, digits and underscores: '$NAME'" >&2; exit 1 ;;
esac

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
DEST="apps/$NAME"
if [ -e "$DEST" ]; then
  echo "$DEST already exists" >&2
  exit 1
fi

TITLE=$(printf '%s' "$NAME" | awk '{printf "%s%s", toupper(substr($0,1,1)), substr($0,2)}')
UPPER=$(printf '%s' "$NAME" | tr 'a-z' 'A-Z')

mkdir -p "$DEST"
cp -r examples/status/package.blood examples/status/src "$DEST/"

# The manifest: the package and the entry point it builds.
sed -i.bak "s/name: \"status\"/name: \"$NAME\"/; s/entry: \"status.main\"/entry: \"$NAME.main\"/" "$DEST/package.blood"
rm -f "$DEST/package.blood.bak"

# The brand: the product's own name, store, cookie and environment variables.
sed -i.bak \
  -e "s/namespace status.brand/namespace $NAME.brand/" \
  -e "s/pub const NAME: str = \"Signal\"/pub const NAME: str = \"$TITLE\"/" \
  -e "s|pub const STORE: str = \"./signal.db\"|pub const STORE: str = \"./$NAME.db\"|" \
  -e "s/pub const COOKIE: str = \"signal_session\"/pub const COOKIE: str = \"${NAME}_session\"/" \
  -e "s/SIGNAL_INSECURE_COOKIES/${UPPER}_INSECURE_COOKIES/" \
  -e "s/SIGNAL_ADMIN_EMAIL/${UPPER}_ADMIN_EMAIL/" \
  -e "s/SIGNAL_ADMIN_PASSWORD/${UPPER}_ADMIN_PASSWORD/" \
  -e "s|/assets/signal.css|/assets/$NAME.css|" \
  -e "s/pub const METRICS_PREFIX: str = \"signal\"/pub const METRICS_PREFIX: str = \"$NAME\"/" \
  "$DEST/src/brand.blood"
rm -f "$DEST/src/brand.blood.bak"
sed -i.bak "s|/assets/signal.css|/assets/$NAME.css|" "$DEST/src/web/app.blood"
rm -f "$DEST/src/web/app.blood.bak"

# Every remaining `status.` is the app's own module path, which is now the new package's.
for file in $(find "$DEST/src" -name '*.blood'); do
  sed -i.bak -e "s/^namespace status$/namespace $NAME/" -e "s/^namespace status\./namespace $NAME./" -e "s/\bstatus\./$NAME./g" "$file"
  rm -f "$file.bak"
done

echo "created $DEST"
echo "  build:   blood build $NAME.main -o build/$NAME"
echo "  run:     ./build/$NAME --port 8090"
echo "  first boot prints the account it makes; set ${UPPER}_ADMIN_PASSWORD to choose it."
echo
echo "checking it..."
blood check "$NAME" 2>&1 | tail -3
blood build "$NAME.main" -o "build/$NAME" 2>&1 | tail -3
if [ -x "build/$NAME" ]; then
  size=$(stat -c %s "build/$NAME")
  echo "built build/$NAME ($((size / 1024)) kB)"
fi
