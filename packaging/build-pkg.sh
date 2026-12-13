#!/bin/sh
# platform: host-agnostic -- shipyard's stage_pkg_from_archive.sh, stage_product.sh, build_component_pkg.sh and set_install_floor.sh run on any host
#   usage: build-pkg.sh UPDATER-APP VERSION OUT-DIR STANDALONE-ARCHIVE
#          VERSION is the pkg's own YYYYMMDD.N. The pkg is derived from the standalone archive
#          build-standalone.sh made for VERSION: shipyard's stage_pkg_from_archive.sh checks it and
#          stages its tree under /usr/local/mavergreen/shims. The manifest keeps bin/ out of the link
#          farm, so nothing lands in /usr/local/mavergreen/bin: agents put shims/bin on their own PATH.
#          With UPDATER-APP, shims-updater.app from shipyard's build_updater.sh, it is wrapped in a
#          10.9.5-floored product archive, OUT-DIR/shims-VERSION.pkg, whose path it prints.
set -eu
U="usage: build-pkg.sh UPDATER-APP VERSION OUT-DIR STANDALONE-ARCHIVE"
[ $# -eq 4 ] || { echo "$U" >&2; exit 2; }
APP=$1
V=$2
OUTDIR=$3
SA=$4
REPO=$(cd "$(dirname "$0")/.." && pwd)
# spec: shipyard scripts/source-date-epoch.sh -- the pkg's mtime is this repo's commit time
export MAVERICKS_ROOT="${MAVERICKS_ROOT:-$REPO}"
die() { echo "build-pkg: $*" >&2; exit 1; }
. "$REPO/build/msc.sh"
printf '%s\n' "$V" | grep -Eq '^[0-9]{8}\.[1-9][0-9]*$' || die "version '$V' is not YYYYMMDD.N"
[ -d "$APP" ] || die "no updater $APP; build it with shipyard's build_updater.sh"
[ "${SA##*/}" = "shims-$V-macos-x86_64.tar.gz" ] || die "$SA is not shims-$V-macos-x86_64.tar.gz"
[ -f "$SA" ] || die "no standalone archive at $SA"
work=$(mktemp -d "${TMPDIR:-/tmp}/shims-pkg.XXXXXX")
trap 'rm -rf "$work"' EXIT
ROOT=$work/root
mkdir -p "$ROOT"
sh "$SHIPYARD_SCRIPTS/stage_pkg_from_archive.sh" --repo "$REPO" \
  "$SA" "$REPO/packaging/shims.standalone-bundled" "$ROOT" >&2
find "$ROOT" -name '._*' -delete
sh "$SHIPYARD_SCRIPTS/stage_product.sh" --stage "$ROOT" --product shims --name "Shims for Mavericks" --version "$V" \
  --exclude bin/ --scripts-out "$work/scripts" --updater-app "$APP" >&2
sh "$SHIPYARD_SCRIPTS/build_component_pkg.sh" --root "$ROOT" --identifier dev.mavergreen.shims \
  --version "$V" --install-location / --scripts "$work/scripts" --out "$work/shims-component.pkg" >&2
mkdir -p "$OUTDIR"
OUT=$OUTDIR/shims-$V.pkg
sh "$SHIPYARD_SCRIPTS/set_install_floor.sh" --identifier dev.mavergreen.shims --title "Shims for Mavericks" \
  --component "$work/shims-component.pkg" --out "$OUT" --require-scripts --host-arch x86_64 >&2
echo "$OUT"
