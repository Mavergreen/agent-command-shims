#!/bin/sh
# platform: macOS-only -- runs the shims the pkg installed, as the 10.9 acceptance job does after installing it
#   usage: smoke-mavericks.sh VERSION
#          Checks the installed pkg: its manifest names agent-command-shims at VERSION, each of the 16 commands in
#          /usr/local/mavergreen/agent-command-shims/bin runs once on a small, finite input and gives the expected
#          output, and /usr/local/mavergreen/bin holds no link into agent-command-shims. Uses only what stock 10.9
#          has: no git, no python3. Without VERSION, or with no agent-command-shims installed, it exits 77.
#          Its helper:
#          check NAME EXPECTED CMD...: CMD, under a 20-second alarm with stdin from /dev/null, prints EXPECTED and exits 0
set -eu
P=/usr/local/mavergreen/agent-command-shims
B=$P/bin
want="${1:-}"
[ -n "$want" ] || { echo "smoke-mavericks: no VERSION given, so there is no installed pkg to check -- skipping"; exit 77; }
[ -f "$P/mavergreen.plist" ] || { echo "smoke-mavericks: no agent-command-shims installed at $P -- skipping"; exit 77; }

T="$(mktemp -d "${TMPDIR:-/tmp}/agent-command-shims-smoke.XXXXXX")"
trap 'rm -rf "$T"' EXIT
fails=0
fail() { echo "FAIL: $*" >&2; fails=$((fails+1)); }
limit() { /usr/bin/perl -e 'alarm 20; exec @ARGV or die "exec $ARGV[0]: $!\n"' "$@"; }
check() {
  _n=$1 _w=$2; shift 2
  _rc=0; _got="$(limit "$@" < /dev/null 2> "$T/err")" || _rc=$?
  if [ "$_rc" -ne 0 ]; then fail "$_n exited $_rc: $(cat "$T/err")"; return 0; fi
  [ "$_got" = "$_w" ] || fail "$_n printed '$_got', expected '$_w'"
}

got="$(/usr/libexec/PlistBuddy -c 'Print :version' "$P/mavergreen.plist" 2>&1)" || got="(unreadable: $got)"
[ "$got" = "$want" ] || fail "the installed manifest's version is $got, expected $want"

printf 'b\na\na\n' > "$T/in"
printf 'x\ny\n' > "$T/two"
ln -s in "$T/link"
real="$(cd "$T" && pwd -P)"

check base64   aGk=             sh -c 'printf hi | "$1" -w 0' sh "$B/base64"
check cat      'a$'             sh -c 'printf "a\n" | "$1" -E' sh "$B/cat"
check date     1970-01-01       "$B/date" -u -d @0 +%Y-%m-%d
check env      shims-smoke      "$B/env" -u SMOKE_UNSET /bin/echo shims-smoke
check head     "$(printf 'b\na')" "$B/head" -n -1 "$T/in"
check mktemp   ok               sh -c 'f="$(TMPDIR="$2" "$1")" && [ -f "$f" ] && echo ok' sh "$B/mktemp" "$T"
check paste    "$(printf 'x\ty')" sh -c '"$1" -s < "$2"' sh "$B/paste" "$T/two"
check readlink "$real/in"       "$B/readlink" -f "$T/link"
check realpath "$real/in"       "$B/realpath" "$T/link"
check sed      B                sh -c 'printf "b\n" | "$1" -r "s/(b)/B/"' sh "$B/sed"
check setsid   ok               "$B/setsid" /bin/echo ok
check sort     "$(printf '1.2\n1.10')" sh -c 'printf "1.10\n1.2\n" | "$1" -V' sh "$B/sort"
check tac      "$(printf 'a\na\nb')" "$B/tac" "$T/in"
check timeout  ok               "$B/timeout" 10 /bin/echo ok
check uniq     "$(printf 'b\na')" "$B/uniq" -w 1 "$T/in"
check xargs    ''               sh -c ': | "$1" -r /bin/echo ran' sh "$B/xargs"

n="$(ls "$B" | wc -l | tr -d ' ')"
[ "$n" -eq 16 ] || fail "$B holds $n commands, and this smoke runs 16"

if [ -d /usr/local/mavergreen/bin ]; then
  for f in /usr/local/mavergreen/bin/* /usr/local/mavergreen/bin/.[!.]*; do
    [ -L "$f" ] || continue
    case "$(/usr/bin/readlink "$f")" in
      *agent-command-shims/*) fail "$f links into agent-command-shims: $(/usr/bin/readlink "$f")" ;;
    esac
  done
fi

[ "$fails" -eq 0 ] || { echo "smoke-mavericks: $fails failure(s)" >&2; exit 1; }
echo "ok: agent-command-shims $want installed, 16 commands ran, nothing linked into /usr/local/mavergreen/bin"
