#!/bin/sh
# platform: host-agnostic -- shipyard's stage_standalone.sh and check-standalone-archive.sh run on any host
#   usage: build-standalone.sh VERSION OUT-DIR
#          The standalone archive, the release's primary form: OUT-DIR/agent-command-shims-VERSION-macos-x86_64.tar.gz,
#          whose path it prints. VERSION is the release's YYYYMMDD.N. It holds tree/ as committed at
#          HEAD: the shims in bin/, the helper they load from lib/, and share/agent-command-shims/env.sh, which
#          agents source to put bin/ first on PATH. Unpacked anywhere, the commands run from bin/ with nothing
#          else from Mavergreen. build-pkg.sh derives the pkg from it.
set -eu
U="usage: build-standalone.sh VERSION OUT-DIR"
[ $# -eq 2 ] || { echo "$U" >&2; exit 2; }
V=$1
OUTDIR=$2
REPO=$(cd "$(dirname "$0")/.." && pwd)
# spec: shipyard scripts/source-date-epoch.sh -- the archive's mtime is this repo's commit time
export MAVERICKS_ROOT="${MAVERICKS_ROOT:-$REPO}"
die() { echo "build-standalone: $*" >&2; exit 1; }
. "$REPO/build/msc.sh"
printf '%s\n' "$V" | grep -Eq '^[0-9]{8}\.[1-9][0-9]*$' || die "version '$V' is not YYYYMMDD.N"
[ ! -s "$REPO/packaging/agent-command-shims.standalone-bundled" ] || die "packaging/agent-command-shims.standalone-bundled names a requirement, and agent-command-shims bundles none"
work=$(mktemp -d "${TMPDIR:-/tmp}/agent-command-shims-standalone.XXXXXX")
trap 'rm -rf "$work"' EXIT
ROOT=$work/root
T=$ROOT/usr/local/mavergreen/agent-command-shims
mkdir -p "$T"
if command -v git >/dev/null 2>&1 && git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1; then
  if [ -n "$(git -C "$REPO" status --porcelain -- tree)" ]; then
    echo "build-standalone: tree/ has uncommitted changes, which this archive leaves out (it stages tree/ as committed at HEAD)" >&2
  fi
  git -C "$REPO" archive -o "$work/tree.tar" HEAD tree
  tar -xf "$work/tree.tar" -C "$work"
  rm -f "$work/tree.tar"
  cp -Rp "$work/tree/." "$T/"
  rm -rf "$work/tree"
else
  echo "build-standalone: no git here; staging tree/ as it is on disk, tracked or not" >&2
  cp -Rp "$REPO/tree/." "$T/"
fi
find "$ROOT" -name '._*' -delete
mkdir -p "$OUTDIR"
OUT=$OUTDIR/agent-command-shims-$V-macos-x86_64.tar.gz
sh "$SHIPYARD_SCRIPTS/stage_standalone.sh" "$ROOT" agent-command-shims "$V" x86_64 "$OUT" >&2
sh "$SHIPYARD_SCRIPTS/check-standalone-archive.sh" --repo "$REPO" "$OUT" >&2 \
  || { rm -f "$OUT"; die "check-standalone-archive.sh refused $OUT"; }
echo "$OUT"
