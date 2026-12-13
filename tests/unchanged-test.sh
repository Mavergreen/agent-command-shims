#!/bin/sh
# platform: macOS-only -- compares each shim with 10.9's own tool
#   usage: tests/unchanged-test.sh [TOOL]...   (default: every shim whose tool 10.9 has)
#   Each line of tests/unchanged/TOOL.calls is a call 10.9's TOOL takes, as <stdin-fixture>|<args>: the fixture
#   names a file under tests/unchanged/input/, and the args are shell words, read by sh, or by zsh -f when the
#   fixture is written zsh:FIXTURE (zsh does not split an unquoted $SP, which holds "file with spaces"). A call
#   whose fixture is not there fails, rather than comparing two runs that both lack their input. Blank
#   lines and lines starting with # are skipped. Each call runs twice, as 10.9's TOOL and as the shim, from the
#   same freshly made directory and with the same small environment, and must give the same stdout, the same
#   stderr once the program's path is reduced to its name, the same exit status and the same files after, by
#   name, mode and checksum. mktemp's random characters are masked. The inputs are a few KB of fixtures, and
#   every call runs under a 20-second alarm.
#          EXPECTED lists the calls whose difference is known: TOOL|FIXTURE|ARGS, exactly as in TOOL.calls, then a tab and why.
#            Those marked decided are the shim reading a call as GNU does, on purpose; the undecided wait for the maintainer.
#          Each call starts in a copy of $H/seed: every fixture, and names with spaces, a leading -, and links.
#          Its helper:
#          run WHO PROGRAM FIXTURE ARGS: one call, from a fresh $RUN, into $H/WHO.out, .err, .rc and .ls
set -eu
. "$(dirname "$0")/lib/harness.sh"
h_setup
SB="$H_REPO/tree/bin"
U="$H_REPO/tests/unchanged"
RUN="$H/run"

EXPECTED='sed|lines|-i -e s/alpha/ALPHA/ lines	decided: after -i, a suffix not starting with . or ~ is GNU'"'"'s next argument
sed|lines|-i bak s/alpha/ALPHA/ lines	decided: after -i, a suffix not starting with . or ~ is GNU'"'"'s next argument
base64|b64|-d	decided: -d decodes, as GNU'"'"'s, where 10.9'"'"'s means debug
base64|lines|-d -i lines	decided: -d decodes, as GNU'"'"'s, where 10.9'"'"'s means debug
cat|cat-mix|-e	undecided: in a UTF-8 locale 10.9 passes bytes over 0177 through; the shim shows them as M-, as GNU and C do
cat|cat-mix|-t	undecided: in a UTF-8 locale 10.9 passes bytes over 0177 through; the shim shows them as M-, as GNU and C do
cat|cat-mix|-v	undecided: in a UTF-8 locale 10.9 passes bytes over 0177 through; the shim shows them as M-, as GNU and C do
cat|binary|-v	undecided: in a UTF-8 locale 10.9 passes bytes over 0177 through; the shim shows them as M-, as GNU and C do
date|empty|-u -r -86400	undecided: the shim reads a negative -r as a file, where 10.9 reads seconds before 1970'

oracle() {
  case "$1" in
    cat|date) printf '/bin/%s\n' "$1" ;;
    *) printf '/usr/bin/%s\n' "$1" ;;
  esac
}

mkdir "$H/seed"
cp "$U"/input/* "$H/seed/"
(
  cd "$H/seed"
  cp lines "file with spaces"
  cp dups ./-dash
  ln -s lines link
  ln -s "file with spaces" "link with spaces"
  ln -s lines ./-dashlink
  ln -s nowhere dangling
  ln -s sub/lines deep
  mkdir sub hdir
  cp lines sub/lines
)
[ $? -eq 0 ] || exit 1

LISTING='use strict; use warnings; use File::Find; use Digest::MD5;
find({ no_chdir => 1, wanted => sub {
  return if $_ eq ".";
  my @s = lstat $_ or return;
  my $what = -l _ ? "-> " . readlink($_) : -d _ ? "dir" : do {
    open(my $f, "<", $_) or die "$_: $!\n"; binmode $f; Digest::MD5->new->addfile($f)->hexdigest };
  printf "%04o %s %s\n", $s[2] & 07777, $_, $what } }, ".")'
STRIP='my ($t, @p) = @ARGV[0 .. 3]; @ARGV = ();
while (<>) { for my $p (@p) { s/\Q$p\E/$t/g } print }'
MASK='while (<>) { s{\.[A-Za-z0-9]{6,8}(?![A-Za-z0-9])}{.RANDOM}g; print }'

run() {
  rm -rf "$RUN"
  cp -Rp "$H/seed" "$RUN"
  case "$3" in
    zsh:*) _r_fix=${3#zsh:} _r_sh=/bin/zsh _r_opt=-f ;;
    *) _r_fix=$3 _r_sh=/bin/sh _r_opt=-e ;;
  esac
  set +e
  ( cd "$RUN" && /usr/bin/env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin HOME="$RUN" TMPDIR="$RUN/" \
      LANG=en_US.UTF-8 TZ=America/New_York SP='file with spaces' P="$2" A="$4" \
      "$_r_sh" "$_r_opt" -c 'eval "set -- $A"; exec /usr/bin/perl -e '"'"'delete $ENV{_}; delete $ENV{A}; delete $ENV{P}; alarm 20; exec { $ARGV[0] } @ARGV or exit 127'"'"' "$P" "$@"' \
      <"$U/input/$_r_fix" >"$H/$1.out" 2>"$H/$1.err" )
  echo $? >"$H/$1.rc"
  set -e
  ( cd "$RUN" && /usr/bin/perl -e "$LISTING" ) | LC_ALL=C sort >"$H/$1.ls"
}

show() { printf '  %s %s:\n' "$1" "$2"; /usr/bin/od -c "$H/$1.$2" | sed -n '1,8s/^/    /p'; }

TOOLS="${*:-base64 cat date env head mktemp paste readlink sed sort uniq xargs}"
SUMMARY=
for T in $TOOLS; do
  O="$(oracle "$T")"
  _n=0 _x=0
  while IFS= read -r LINE || [ -n "$LINE" ]; do
    case "$LINE" in ''|'#'*) continue ;; esac
    FIX=${LINE%%|*} ARGS=${LINE#*|}
    KEY="$T|$LINE"
    if [ ! -f "$U/input/${FIX#zsh:}" ]; then
      echo "FAIL: $T.calls names a fixture that is not in tests/unchanged/input: ${FIX#zsh:} ($LINE)" >&2
      H_FAILS=$((H_FAILS+1))
      continue
    fi
    _n=$((_n+1))
    run o "$O" "$FIX" "$ARGS"
    run s "$SB/$T" "$FIX" "$ARGS"
    for _w in o s; do
      /usr/bin/perl -e "$STRIP" "$T" "$O" "$SB/$T" "/usr/bin/$T" <"$H/$_w.err" >"$H/$_w.err1"
      if [ "$T" = mktemp ]; then
        for _f in out err1 ls; do /usr/bin/perl -e "$MASK" <"$H/$_w.$_f" >"$H/$_w.m" && mv "$H/$_w.m" "$H/$_w.$_f"; done
      fi
    done
    _diff=
    cmp -s "$H/o.out" "$H/s.out" || _diff="$_diff stdout"
    cmp -s "$H/o.err1" "$H/s.err1" || _diff="$_diff stderr"
    cmp -s "$H/o.rc" "$H/s.rc" || _diff="$_diff status($(cat "$H/o.rc") vs $(cat "$H/s.rc"))"
    cmp -s "$H/o.ls" "$H/s.ls" || _diff="$_diff files"
    _why="$(printf '%s\n' "$EXPECTED" | while IFS= read -r _e; do
      [ "${_e%%	*}" != "$KEY" ] || { printf '%s\n' "${_e#*	}"; break; }; done)"
    if [ -n "$_why" ]; then
      if [ -n "$_diff" ]; then
        _x=$((_x+1))
        echo "expected difference: $T $ARGS <$FIX:$_diff ($_why)"
      else
        echo "FAIL: listed as an expected difference, but the same: $KEY" >&2
        H_FAILS=$((H_FAILS+1))
      fi
    elif [ -n "$_diff" ]; then
      echo "FAIL: $T $ARGS <$FIX differs in:$_diff" >&2
      for _p in out err1; do show o $_p >&2; show s $_p >&2; done
      diff "$H/o.ls" "$H/s.ls" | sed 's/^/    /' >&2 || :
      H_FAILS=$((H_FAILS+1))
    fi
  done <"$U/$T.calls"
  SUMMARY="$SUMMARY $T=$_n"
  [ "$_x" -eq 0 ] || SUMMARY="$SUMMARY($_x expected)"
done
echo "calls:$SUMMARY"
h_done
