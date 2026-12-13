#!/bin/sh
# platform: host-agnostic -- shipyard's pkg_read.sh reads the pkg with stevedore, gzip and cpio
#   usage: verify-pkg.sh PKG
#          Fails, naming the first problem, unless PKG's dev.mavergreen.shims component installs each of
#          the 16 shims, executable, under usr/local/mavergreen/shims/bin/ and nothing else there,
#          lib/canonical.pl beside it, the updater app and its LaunchAgent, and a manifest whose
#          exports-exclude keeps bin/ out of the link farm.
set -eu
[ $# -eq 1 ] || { echo "usage: verify-pkg.sh PKG" >&2; exit 2; }
pkg=$1
[ -f "$pkg" ] || { echo "verify-pkg: no such package: $pkg" >&2; exit 1; }
REPO=$(cd "$(dirname "$0")/.." && pwd)
. "$REPO/build/msc.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/shims-verify-pkg.XXXXXX")"
trap 'rm -rf "$work"' EXIT
fail() { echo "verify-pkg: $*" >&2; exit 1; }
PR="$SHIPYARD_SCRIPTS/pkg_read.sh"
sh "$PR" expand "$pkg" "$work/x" || fail "cannot expand $pkg"
sh "$PR" list "$work/x" dev.mavergreen.shims > "$work/list" || fail "cannot list the dev.mavergreen.shims component"
t=./usr/local/mavergreen/shims
mode() { awk -F'\t' -v p="$1" '$1 == p { print $2 }' "$work/list"; }
cmds="base64 cat date env head mktemp paste readlink realpath sed setsid sort tac timeout uniq xargs"
for c in $cmds; do
  m="$(mode "$t/bin/$c")"
  [ -n "$m" ] || fail "payload lacks ${t#./}/bin/$c"
  case "$m" in 1007[0-7][0-7]) ;; *) fail "${t#./}/bin/$c is mode $m, not an executable file" ;; esac
done
extra=""
for c in $(sed -n "s|^$t/bin/\([^	]*\)	.*|\1|p" "$work/list"); do
  case " $cmds " in *" $c "*) ;; *) extra="$extra $c" ;; esac
done
[ -z "$extra" ] || fail "payload has more in ${t#./}/bin than the 16 shims: $extra"
[ -n "$(mode "$t/lib/canonical.pl")" ] || fail "payload lacks ${t#./}/lib/canonical.pl"
[ -n "$(mode "$t/mavergreen.plist")" ] || fail "payload lacks ${t#./}/mavergreen.plist"
[ -n "$(mode "./Library/Application Support/Mavergreen/shims-updater.app/Contents/Info.plist")" ] \
  || fail "payload lacks Library/Application Support/Mavergreen/shims-updater.app"
[ -n "$(mode "./Library/LaunchAgents/dev.mavergreen.shims-updatecheck.plist")" ] \
  || fail "payload lacks Library/LaunchAgents/dev.mavergreen.shims-updatecheck.plist"
ex="$(sh "$PR" plist "$work/x" exports-exclude:0 2>/dev/null)" || fail "the manifest has no exports-exclude"
[ "$ex" = "bin/" ] || fail "the manifest's exports-exclude starts with '$ex', not bin/"
! sh "$PR" plist "$work/x" exports-exclude:1 >/dev/null 2>&1 || fail "the manifest's exports-exclude holds more than bin/"
