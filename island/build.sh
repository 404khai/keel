#!/usr/bin/env bash
# Rebuilds the Wasm island: compiles island/view.blood with `pkg/ui/web`'s browser host, then
# regenerates src/web/island_assets.blood. Needs a Blood checkout (for tools/ui-preview) and rsync.
#
#   BLOOD=/path/to/blood island/build.sh
#
# The committed assets mean a normal `blood build` never runs this.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
blood="${BLOOD:-$HOME/blood}"
[ -d "$blood/tools/ui-preview" ] || { echo "set BLOOD to a Blood checkout" >&2; exit 1; }

PREVIEW_HEIGHT=208 bash "$blood/tools/ui-preview/build.sh" "$here/view.blood" "$here/out"
"$here/embed.sh"
