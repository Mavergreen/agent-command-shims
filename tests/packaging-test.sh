#!/bin/sh
# platform: host-agnostic -- shipyard's stage_standalone.sh, pkg_read.sh and stevedore build and read the pkg on any host;
#   the install steps run against a temporary target root, never "/"
#   usage: packaging-test.sh
#          Builds the standalone archive and the pkg derived from it, at a stand-in version, and checks
#          both: the archive passes check-standalone-archive.sh and holds tree/ as committed; the pkg
#          installs every command under usr/local/mavergreen/agent-command-shims/bin/ with lib/canonical.pl and share/agent-command-shims/env.sh beside it,
#          its manifest keeps bin/ out of the link farm, and installed into a scratch root, linking it
#          leaves /usr/local/mavergreen/bin empty while the commands run from the tree.
#          AGENT_COMMAND_SHIMS_UPDATER_APP names an agent-command-shims-updater.app built by shipyard's build_updater.sh; without it
#          the pkg carries a stand-in with the registry's identity, the family key and a script for its
#          executable, and verify-pkg.sh's Mach-O check of the executable is skipped, saying so. A
#          stand-in carrying another key must fail verify-pkg.sh.
set -eu
# platform: stock 10.9 (the acceptance job's guest) has no git without the Command Line Tools, and this test lists tree/ with it
git -C "$(dirname "$0")/.." rev-parse --git-dir > /dev/null 2>&1 || { echo "packaging-test: git cannot read this checkout here -- skipping"; exit 77; }
. "$(dirname "$0")/lib/harness.sh"
h_setup
. "$H_REPO/build/msc.sh"
PR="$SHIPYARD_SCRIPTS/pkg_read.sh"
SD="$(sh "$SHIPYARD_SCRIPTS/fetch_stevedore.sh")"
# spec: shipyard scripts/mavergreen.sh -- without PlistBuddy, link reads each manifest with $STEVEDORE
STEVEDORE=$SD; export STEVEDORE
limit() { /usr/bin/perl -e 'alarm 120; exec @ARGV or die "exec $ARGV[0]: $!\n"' "$@"; }

V=20261010.1
SAN="agent-command-shims-$V-macos-x86_64.tar.gz"

stand_in() {
  mkdir -p "$1/agent-command-shims-updater.app/Contents/MacOS"
  printf '#!/bin/sh\n' > "$1/agent-command-shims-updater.app/Contents/MacOS/agent-command-shims-updater"
  chmod 755 "$1/agent-command-shims-updater.app/Contents/MacOS/agent-command-shims-updater"
  printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' '<plist version="1.0"><dict>' \
    "<key>CFBundleIdentifier</key><string>$(sh "$SHIPYARD_SCRIPTS/product-name.sh" updater-bundle-id agent-command-shims)</string>" \
    "<key>SUFeedURL</key><string>$(sh "$SHIPYARD_SCRIPTS/product-name.sh" feed agent-command-shims)</string>" \
    "<key>SUPublicEDKey</key><string>$2</string><key>CFBundleExecutable</key><string>agent-command-shims-updater</string>" \
    "<key>CFBundleShortVersionString</key><string>$V</string><key>CFBundleVersion</key><string>$V</string>" \
    '</dict></plist>' > "$1/agent-command-shims-updater.app/Contents/Info.plist"
}
KEY="$(tr -d '[:space:]' < "$H_REPO/updater/ed25519_key.pub")"
APP="${AGENT_COMMAND_SHIMS_UPDATER_APP:-}"
VF=""
if [ -z "$APP" ]; then
  stand_in "$H/updater" "$KEY"
  APP="$H/updater/agent-command-shims-updater.app"
  VF=--stand-in-updater
  echo "SKIP: no AGENT_COMMAND_SHIMS_UPDATER_APP, so the pkg carries a stand-in updater and verify-pkg.sh does not check its executable is Mach-O" >&2
fi

git -C "$H_REPO" ls-files tree/bin | sed 's|^tree/bin/||' | LC_ALL=C sort > "$H/commands"
h_assert_eq 16 "$(wc -l < "$H/commands" | tr -d ' ')" "tree/bin holds the 16 shims"

rc=0; sa="$(limit sh "$H_REPO/packaging/build-standalone.sh" "$V" "$H/dist" 2>"$H/bs.err")" || rc=$?
h_assert_eq 0 "$rc" "build-standalone.sh builds the archive: $(cat "$H/bs.err")"
h_assert_eq "$H/dist/$SAN" "$sa" "build-standalone.sh prints the archive's path, and only that"
rc=0; out="$(limit sh "$SHIPYARD_SCRIPTS/check-standalone-archive.sh" --repo "$H_REPO" "$H/dist/$SAN" 2>&1)" || rc=$?
h_assert_eq 0 "$rc" "check-standalone-archive.sh accepts the archive: $out"
tar -tzf "$H/dist/$SAN" 2>/dev/null | sed 's|/$||' | LC_ALL=C sort > "$H/sa.list" || :
{ printf '%s\n' "agent-command-shims-$V" "agent-command-shims-$V/bin" "agent-command-shims-$V/lib" \
    "agent-command-shims-$V/share" "agent-command-shims-$V/share/agent-command-shims"
  git -C "$H_REPO" ls-files tree | sed "s|^tree/|agent-command-shims-$V/|"
} | LC_ALL=C sort > "$H/sa.want"
rc=0; d="$(diff "$H/sa.want" "$H/sa.list" 2>&1)" || rc=$?
h_assert_eq 0 "$rc" "the archive is agent-command-shims-$V/ holding tree/ as committed, bin/, lib/ and share/: $d"

rc=0; pkg="$(AGENT_COMMAND_SHIMS_UPDATER_APP="$APP" limit sh "$H_REPO/packaging/build-pkg.sh" "$V" "$H/dist" "$H/dist/$SAN" 2>"$H/bp.err")" || rc=$?
h_assert_eq 0 "$rc" "build-pkg.sh derives the pkg from the archive: $(cat "$H/bp.err")"
h_assert_eq "$H/dist/agent-command-shims-$V.pkg" "$pkg" "build-pkg.sh prints the pkg's path, and only that"
rc=0; out="$(limit sh "$H_REPO/packaging/verify-pkg.sh" $VF "$H/dist/agent-command-shims-$V.pkg" 2>&1)" || rc=$?
h_assert_eq 0 "$rc" "verify-pkg.sh accepts the pkg: $out"
if [ -n "$VF" ]; then
  rc=0; out="$(limit sh "$H_REPO/packaging/verify-pkg.sh" "$H/dist/agent-command-shims-$V.pkg" 2>&1)" || rc=$?
  h_assert_eq "1 verify-pkg: Library/Application Support/Mavergreen/agent-command-shims-updater.app/Contents/MacOS/agent-command-shims-updater is not a Mach-O file" "$rc $out" "without --stand-in-updater, verify-pkg.sh refuses an updater that is not Mach-O"
fi
stand_in "$H/badkey" "AAAA$KEY"
rc=0; AGENT_COMMAND_SHIMS_UPDATER_APP="$H/badkey/agent-command-shims-updater.app" limit sh "$H_REPO/packaging/build-pkg.sh" "$V" "$H/badkey/dist" "$H/dist/$SAN" >/dev/null 2>&1 || rc=$?
h_assert_eq 0 "$rc" "build-pkg.sh builds a pkg around an updater with another key"
rc=0; out="$(limit sh "$H_REPO/packaging/verify-pkg.sh" --stand-in-updater "$H/badkey/dist/agent-command-shims-$V.pkg" 2>&1)" || rc=$?
h_assert_contains "$rc $out" "1 verify-pkg: the updater's SUPublicEDKey is 'AAAA$KEY'" "verify-pkg.sh refuses an updater whose SUPublicEDKey is not updater/ed25519_key.pub"

sh "$PR" expand "$H/dist/agent-command-shims-$V.pkg" "$H/x" 2>/dev/null || :
sh "$PR" list "$H/x" dev.mavergreen.agent-command-shims > "$H/list" 2>/dev/null || :
sed -n 's|^\./usr/local/mavergreen/agent-command-shims/bin/\([^/	]*\)	1007[0-7][0-7].*|\1|p' "$H/list" | LC_ALL=C sort > "$H/pkg.commands"
rc=0; d="$(diff "$H/commands" "$H/pkg.commands" 2>&1)" || rc=$?
h_assert_eq 0 "$rc" "the pkg installs every shim, executable, under usr/local/mavergreen/agent-command-shims/bin/: $d"
h_assert_eq 1 "$(grep -c '^\./usr/local/mavergreen/agent-command-shims/lib/canonical\.pl	' "$H/list" || :)" "the pkg installs lib/canonical.pl beside bin/"
h_assert_eq 1 "$(grep -c '^\./usr/local/mavergreen/agent-command-shims/share/agent-command-shims/env\.sh	' "$H/list" || :)" "the pkg installs share/agent-command-shims/env.sh beside bin/"
h_assert_eq "dev.mavergreen.agent-command-shims
agent-command-shims
$V
bin/" "$(sh "$PR" plist "$H/x" identifier product version exports-exclude:0 2>&1)" "the manifest names agent-command-shims at $V and keeps bin/ out of the link farm"
rc=0; sh "$PR" plist "$H/x" exports-exclude:1 >/dev/null 2>&1 || rc=$?
h_assert_eq 1 "$rc" "exports-exclude holds bin/ alone"
h_assert_eq "distribution os-version-min 10.9.5" "$(sh "$PR" facts "$H/dist/agent-command-shims-$V.pkg" 2>/dev/null | grep '^distribution os-version-min ' || :)" "the pkg's install floor is 10.9.5"

ROOT="$H/root"; mkdir "$ROOT"
C="$H/x/agent-command-shims-component.pkg"; B="$H/x/mavergreen-base.pkg"
rc=0
{ sh "$C/Scripts/preinstall" pkg dest "$ROOT" \
  && sh "$PR" payload "$H/x" dev.mavergreen.base "$ROOT" \
  && sh "$PR" payload "$H/x" dev.mavergreen.agent-command-shims "$ROOT" \
  && sh "$B/Scripts/postinstall" pkg dest "$ROOT" \
  && sh "$C/Scripts/postinstall" pkg dest "$ROOT"; } > "$H/install.log" 2>&1 || rc=$?
h_assert_eq 0 "$rc" "the pkg's install scripts run against a scratch root: $(cat "$H/install.log")"
rc=0; out="$(limit "$ROOT/usr/local/bin/mavergreen" --root "$ROOT" link agent-command-shims 2>&1)" || rc=$?
h_assert_eq 0 "$rc" "mavergreen --root ROOT link agent-command-shims succeeds: $out"
h_assert_eq "" "$(ls -A "$ROOT/usr/local/mavergreen/bin" 2>/dev/null || :)" "linking agent-command-shims puts nothing in /usr/local/mavergreen/bin"
P="$ROOT/usr/local/mavergreen/agent-command-shims"
ls "$P/bin" 2>/dev/null | LC_ALL=C sort > "$H/installed"
rc=0; d="$(diff "$H/commands" "$H/installed" 2>&1)" || rc=$?
h_assert_eq 0 "$rc" "every shim is installed in agent-command-shims/bin: $d"
rc=0; out="$(cd "$H" && limit "$P/bin/realpath" -m root/a/../b 2>&1)" || rc=$?
h_assert_eq "0 $ROOT/b" "$rc $out" "the installed realpath finds lib/canonical.pl from its own location"
h_done
