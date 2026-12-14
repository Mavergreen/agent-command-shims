#!/bin/sh
# platform: host-agnostic -- shipyard's pkg_read.sh reads the pkg with stevedore, gzip and cpio
#   usage: verify-pkg.sh [--stand-in-updater] PKG
#          Fails, naming the first problem, unless PKG's dev.mavergreen.agent-command-shims component installs each of
#          the 16 shims, executable, under usr/local/mavergreen/agent-command-shims/bin/ and nothing else there,
#          lib/canonical.pl beside it, share/agent-command-shims/env.sh, the updater app and its LaunchAgent, and a manifest whose
#          exports-exclude keeps bin/ out of the link farm. The updater must carry the registry's bundle
#          id and feed, updater/ed25519_key.pub as its SUPublicEDKey, and a Mach-O executable;
#          --stand-in-updater (the tests' stand-in, which no clang22 built) skips only the Mach-O check,
#          saying so on stderr.
set -eu
stand_in=""
if [ "${1:-}" = --stand-in-updater ]; then stand_in=1; shift; fi
[ $# -eq 1 ] || { echo "usage: verify-pkg.sh [--stand-in-updater] PKG" >&2; exit 2; }
pkg=$1
[ -f "$pkg" ] || { echo "verify-pkg: no such package: $pkg" >&2; exit 1; }
REPO=$(cd "$(dirname "$0")/.." && pwd)
. "$REPO/build/msc.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/agent-command-shims-verify-pkg.XXXXXX")"
trap 'rm -rf "$work"' EXIT
fail() { echo "verify-pkg: $*" >&2; exit 1; }
PR="$SHIPYARD_SCRIPTS/pkg_read.sh"
sh "$PR" expand "$pkg" "$work/x" || fail "cannot expand $pkg"
sh "$PR" list "$work/x" dev.mavergreen.agent-command-shims > "$work/list" || fail "cannot list the dev.mavergreen.agent-command-shims component"
t=./usr/local/mavergreen/agent-command-shims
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
[ -n "$(mode "$t/share/agent-command-shims/env.sh")" ] || fail "payload lacks ${t#./}/share/agent-command-shims/env.sh"
[ -n "$(mode "$t/mavergreen.plist")" ] || fail "payload lacks ${t#./}/mavergreen.plist"
UA="Library/Application Support/Mavergreen/agent-command-shims-updater.app"
[ -n "$(mode "./$UA/Contents/Info.plist")" ] || fail "payload lacks $UA/Contents/Info.plist"
sh "$PR" payload "$work/x" dev.mavergreen.agent-command-shims "$work/p" || fail "cannot unpack the dev.mavergreen.agent-command-shims payload"
SD="$(sh "$SHIPYARD_SCRIPTS/fetch_stevedore.sh")" || fail "cannot fetch stevedore"
ug() { "$SD" plist get "$work/p/$UA/Contents/Info.plist" "$1" 2>/dev/null || :; }
want="$(sh "$SHIPYARD_SCRIPTS/product-name.sh" updater-bundle-id agent-command-shims)" || fail "the registry has no updater bundle id for agent-command-shims"
[ "$(ug CFBundleIdentifier)" = "$want" ] || fail "the updater's CFBundleIdentifier is '$(ug CFBundleIdentifier)', not $want"
want="$(sh "$SHIPYARD_SCRIPTS/product-name.sh" feed agent-command-shims)" || fail "the registry has no feed for agent-command-shims"
[ "$(ug SUFeedURL)" = "$want" ] || fail "the updater's SUFeedURL is '$(ug SUFeedURL)', not $want"
want="$(tr -d "[:space:]" < "$REPO/updater/ed25519_key.pub")"
[ -n "$want" ] && [ "$(ug SUPublicEDKey)" = "$want" ] || fail "the updater's SUPublicEDKey is '$(ug SUPublicEDKey)', not updater/ed25519_key.pub's $want"
exe="$(ug CFBundleExecutable)"
[ -n "$exe" ] || fail "the updater's Info.plist names no CFBundleExecutable"
case "$(mode "./$UA/Contents/MacOS/$exe")" in
  1007[0-7][0-7]) ;;
  *) fail "payload lacks an executable $UA/Contents/MacOS/$exe" ;;
esac
if [ -n "$stand_in" ]; then
  echo "verify-pkg: SKIP: $UA/Contents/MacOS/$exe is not checked for Mach-O (--stand-in-updater)" >&2
else
  case "$(od -An -tx1 -N4 "$work/p/$UA/Contents/MacOS/$exe" | tr -d " \n")" in
    cffaedfe|cefaedfe|feedfacf|feedface|cafebabe|bebafeca) ;;
    *) fail "$UA/Contents/MacOS/$exe is not a Mach-O file" ;;
  esac
fi
[ -n "$(mode "./Library/LaunchAgents/dev.mavergreen.agent-command-shims-updatecheck.plist")" ] \
  || fail "payload lacks Library/LaunchAgents/dev.mavergreen.agent-command-shims-updatecheck.plist"
ex="$(sh "$PR" plist "$work/x" exports-exclude:0 2>/dev/null)" || fail "the manifest has no exports-exclude"
[ "$ex" = "bin/" ] || fail "the manifest's exports-exclude starts with '$ex', not bin/"
! sh "$PR" plist "$work/x" exports-exclude:1 >/dev/null 2>&1 || fail "the manifest's exports-exclude holds more than bin/"
