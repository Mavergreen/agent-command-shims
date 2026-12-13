#!/bin/sh
# platform: macOS-only -- the shims must stream on 10.9: on 2026-12-12 and 2026-12-13 a shim read /dev/zero
#   into memory until it held 35 GB, and the kernel suspended every session on the machine. Each case feeds
#   a stream that is endless or too big to hold, under a time limit and a watchdog that kills the shim at
#   256 MB of resident memory, since Darwin does not enforce ulimit -v.
#   usage: tests/bounded-test.sh
#          Its helpers:
#          watch.pl SECONDS STOP ERRFILE CMD PROGRAM ARGS...: runs sh -c CMD into /usr/bin/time -l PROGRAM ARGS, each in
#            its own process group, PROGRAM's stdout this one's and its stderr ERRFILE. Every 0.2 s it reads both
#            groups' resident memory and kills both once any process holds more than 262144 KB; it kills both after
#            SECONDS, and with a STOP over 0, kills CMD's group after STOP seconds so PROGRAM sees the end of its input.
#            Each kill, and PROGRAM's exit when not 0, leaves a line in ERRFILE that says so. Each child also runs
#            under alarm, and a sentinel kills both groups if this script dies, however it dies.
#            Exits with PROGRAM's status.
#          run PROGRAM STOP CMD ARGS...: CMD's output into PROGRAM under watch.pl's 20 s limit; sets _bo to the bytes
#            PROGRAM put out, _br to its maximum resident set size in bytes, and _be to anything else on its stderr.
#          bounded TOOL BYTES_OUT LABEL CMD ARGS...: CMD's output piped into the shim ends within 20 s, the shim puts
#            out BYTES_OUT bytes and exits 0, and its resident memory stays under 64 MB.
#          bounded_while TOOL LABEL CMD ARGS...: CMD is endless and holds no newline, so the shim's input is ended after
#            5 s; its resident memory stays under 64 MB.
#          holds_input TOOL INPUT_BYTES LABEL CMD ARGS...: as bounded, for a shim that must hold all its input (sort,
#            tac): it puts out INPUT_BYTES bytes, and its resident memory stays under INPUT_BYTES plus 64 MB.
#          pipe_closes TOOL LABEL CMD ARGS...: CMD's endless output through the shim into `head -n 1`: once head has
#            its line and exits, the shim dies of SIGPIPE within 5 s rather than spinning or buffering. /usr/bin/time
#            exits 1 when its program dies of a signal, so watch.pl's "exit 1" is expected.
set -eu
. "$(dirname "$0")/lib/harness.sh"
h_setup
SB="$H_REPO/tree/bin"

cat > "$H/watch.pl" <<'EOF'
use strict;
use warnings;
use POSIX ();
use Time::HiRes ();
my ($limit, $stop, $err, $cmd, @prog) = @ARGV;
my $cap = 262144;
# a backstop: each child dies of SIGALRM a second after SECONDS, should this script not be there to kill it
my $alarm = 'alarm ' . ($limit + 1) . '; exec @ARGV or exit 127';
open(my $t, '>', $err) or die "watch: $err: $!\n";
close $t;
sub note { open(my $e, '>>', $err) or die "watch: $err: $!\n"; print {$e} "watch: @_\n"; close $e }
pipe(my $r, my $w) or die "watch: pipe: $!\n";
my $prod = fork;
defined $prod or die "watch: fork: $!\n";
if (!$prod) {
    setpgrp(0, 0); close $r;
    open(STDOUT, '>&', $w) or POSIX::_exit(127);
    open(STDERR, '>', '/dev/null') or POSIX::_exit(127);
    exec '/usr/bin/perl', '-e', $alarm, '/bin/sh', '-c', $cmd or POSIX::_exit(127);
}
setpgrp($prod, $prod);
my $tool = fork;
defined $tool or do { kill 'KILL', -$prod; die "watch: fork: $!\n" };
if (!$tool) {
    setpgrp(0, 0); close $w;
    open(STDIN, '<&', $r) or POSIX::_exit(127);
    open(STDERR, '>>', $err) or POSIX::_exit(127);
    exec '/usr/bin/time', '-l', '/usr/bin/perl', '-e', $alarm, @prog or POSIX::_exit(127);
}
setpgrp($tool, $tool);
close $r; close $w;
sub stop_all { kill 'KILL', -$tool, -$prod }
# The sentinel kills both groups if this script dies before saying it is done, even of SIGKILL: it holds the
# only read end of a pipe whose only write end is here.
pipe(my $sr, my $sw) or do { stop_all(); die "watch: pipe: $!\n" };
my $sentinel = fork;
defined $sentinel or do { stop_all(); die "watch: fork: $!\n" };
if (!$sentinel) {
    $SIG{$_} = 'IGNORE' for qw(INT TERM HUP);
    close $sw;
    sysread($sr, my $done, 1) or kill 'KILL', -$tool, -$prod;
    POSIX::_exit(0);
}
close $sr;
$SIG{$_} = sub { stop_all(); exit 1 } for qw(INT TERM HUP);
my ($t0, $stopped, $status) = (Time::HiRes::time(), 0);
while (1) {
    if (waitpid($tool, POSIX::WNOHANG()) == $tool) { $status = $?; last }
    my $el = Time::HiRes::time() - $t0;
    if ($stop > 0 && !$stopped && $el >= $stop) { kill 'KILL', -$prod; $stopped = 1 }
    if ($el >= $limit) { note("timed out after $limit s"); stop_all() }
    for (`/bin/ps -axo pgid=,rss=`) {
        my ($g, $rss) = split;
        next unless defined $rss && ($g == $tool || $g == $prod) && $rss > $cap;
        note("watchdog killed the shim at $rss KB of resident memory, over $cap KB");
        stop_all();
        last;
    }
    Time::HiRes::sleep(0.2);
}
kill 'KILL', -$prod;
waitpid($prod, 0);
syswrite($sw, 'x');
close $sw;
waitpid($sentinel, 0);
my $rc = $status & 127 ? 128 + ($status & 127) : $status >> 8;
note("exit $rc") if $rc;
exit $rc;
EOF

run() {
  _rp=$1 _rs=$2 _rc=$3; shift 3
  _bo="$(set +e; /usr/bin/perl "$H/watch.pl" 20 "$_rs" "$H/bounded.err" "$_rc" "$_rp" "$@" | wc -c | tr -d ' ')"
  _br=$(awk '/maximum resident set size/ { print $1 }' "$H/bounded.err")
  _be="$(grep -v 'maximum resident\|^ *[0-9]' "$H/bounded.err" || true)"
}
under() {
  [ -n "$_br" ] && [ "$_br" -lt "$1" ] || h_assert_eq "under $1 bytes" "${_br:-unknown} bytes" "$2: memory"
}

bounded() {
  _bt=$1 _bw=$2 _bl=$3 _bc=$4; shift 4
  run "$SB/$_bt" 0 "$_bc" "$@"
  h_assert_eq "$_bw" "$_bo" "$_bt shim: $_bl: output size"
  h_assert_eq "" "$_be" "$_bt shim: $_bl: no error, timeout or watchdog kill"
  under 67108864 "$_bt shim: $_bl"
}
bounded_while() {
  _bt=$1 _bl=$2 _bc=$3; shift 3
  run "$SB/$_bt" 5 "$_bc" "$@"
  h_assert_eq "" "$_be" "$_bt shim: $_bl: no error, timeout or watchdog kill"
  under 67108864 "$_bt shim: $_bl"
}
holds_input() {
  _bt=$1 _bw=$2 _bl=$3 _bc=$4; shift 4
  run "$SB/$_bt" 0 "$_bc" "$@"
  h_assert_eq "$_bw" "$_bo" "$_bt shim: $_bl: output size"
  h_assert_eq "" "$_be" "$_bt shim: $_bl: no error, timeout or watchdog kill"
  under $((_bw + 67108864)) "$_bt shim: $_bl"
}
pipe_closes() {
  _bt=$1 _bl=$2 _bc=$3; shift 3
  _bo="$(set +e; /usr/bin/perl "$H/watch.pl" 5 0 "$H/bounded.err" "$_bc" "$SB/$_bt" "$@" | /usr/bin/head -n 1 | wc -l | tr -d ' ')"
  h_assert_eq 1 "$_bo" "$_bt shim: $_bl: puts out a line"
  h_assert_eq "" "$(grep '^watch:' "$H/bounded.err" | grep -v '^watch: exit 1$' || true)" "$_bt shim: $_bl: no timeout or watchdog kill"
}

MB200="dd if=/dev/zero bs=1048576 count=200 2>/dev/null"
LINES10M="yes | /usr/bin/head -n 10000000"

bounded head 0 "-c 0 of endless input reads none of it" "cat /dev/zero" -c 0
bounded head 0 "-n 0 of endless input reads none of it" "yes" -n 0
bounded head 0 "-0 of endless input reads none of it" "yes" -0
bounded head 3 "--bytes=3 of endless input stops after 3 bytes" "cat /dev/zero" --bytes=3
bounded head 4 "--lines=2 of endless input stops after 2 lines" "yes" --lines=2
bounded head 4 "-q -n 2 of endless input stops after 2 lines" "yes" -q -n 2
bounded head 209715199 "-c -1 of 200 MB holds only the last byte" "$MB200" -c -1
bounded head 19999998 "-n -1 of 10,000,000 lines holds only the last line" "$LINES10M" -n -1
bounded_while head "--lines=2 of one endless line prints it as it arrives" "cat /dev/zero" --lines=2
bounded_while head "-q -n 2 of one endless line prints it as it arrives" "cat /dev/zero" -q -n 2
bounded_while head "-n 2 of one endless line prints it as it arrives" "cat /dev/zero" -n 2
bounded_while head "plain, one endless line" "cat /dev/zero"
bounded_while cat "-nE of one endless line prints it as it arrives" "cat /dev/zero" -nE
bounded_while cat "-A of one endless line prints it as it arrives" "cat /dev/zero" -A

# platform: 10.9's base64 takes about 50 s on 200 MB, and when its output fills its last line, its -b COLS adds an
#   empty line, which GNU's -w COLS does not
/usr/bin/perl "$H/watch.pl" 90 0 "$H/bounded.err" "$MB200" /usr/bin/base64 -b 76 > "$H/zero.b64" || true
h_assert_eq "" "$(grep '^watch:' "$H/bounded.err" || true)" "/usr/bin/base64 -b 76 of 200 MB, for the expected sizes: no timeout or watchdog kill"
bounded base64 $(($(wc -c < "$H/zero.b64") - $(grep -c '^$' "$H/zero.b64" || true))) "-w 76 of 200 MB encodes it in chunks" "$MB200" -w 76
W0="$(tr -d '\n' < "$H/zero.b64" | wc -c | tr -d ' ')"
bounded base64 "$W0" "-w 0 of 200 MB encodes it in chunks" "$MB200" -w 0
bounded base64 209715200 "-d of 200 MB decodes it in chunks" "cat \"\$H/zero.b64\"" -d # portability-ok: tests the shim's GNU -d

bounded uniq 10 "--count of 3,000,000 equal lines holds one of them" "yes | /usr/bin/head -n 3000000" --count
bounded uniq 6000000 "-D of 3,000,000 equal lines holds one of them" "yes | /usr/bin/head -n 3000000" -D

LINES100MB="yes $(printf '%099d' 0) | /usr/bin/head -n 1048576"
holds_input tac 104857600 "100 MB of lines holds about only the input" "$LINES100MB"

# platform: perl 5.16's sort costs about 64 bytes a line, so 100 MB of 100-byte lines would take about 200 MB
LONG100MB="yes $(printf '%0999d' 0) | /usr/bin/head -c 104857600"
holds_input sort 104857601 "-V of 100 MB of 1000-byte lines holds about only the input" "$LONG100MB" -V

pipe_closes cat "-nE of endless lines" "yes" -nE
pipe_closes base64 "-w 76 of endless input" "cat /dev/zero" -w 76
pipe_closes uniq "-D of endless equal lines" "yes" -D

h_done
