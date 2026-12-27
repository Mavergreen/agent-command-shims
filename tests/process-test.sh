#!/bin/sh
# platform: macOS-only -- timeout and setsid stand in for GNU's and util-linux's on Mac OS X 10.9, which has neither
#   Each timeout case is checked against GNU timeout too, when pkgsrc's is installed.
#   usage: tests/process-test.sh
#          Its helpers:
#          capped PROGRAM ARGS...: runs PROGRAM as the leader of a new process group, and exits with its status
#            (128+N if signal N killed it). After 60 s it kills that group and every process below PROGRAM, then
#            exits 142 saying so; it does the same, exiting 143, if it is signalled or this script dies, however it
#            dies. An alarm set before exec would not do: timeout sets its own alarm, which replaces it. Killing
#            the group alone would not do either: timeout puts its command in a group of its own.
#          capped_tree PROGRAM ARGS...: as capped, but PROGRAM stays in this script's process group, as setsid's
#            in-place cases need, so only the processes below it are killed
#          expect IMPL PROGRAM STATUS SECONDS ARGS...: PROGRAM ARGS exits STATUS within SECONDS
set -eu
. "$(dirname "$0")/lib/harness.sh"
h_setup
SB="$H_REPO/tree/bin"
PERL=/usr/bin/perl

cat > "$H/capped.pl" <<'EOF'
use strict;
use warnings;
use POSIX ();
use Time::HiRes ();
my ($mode, $main, $limit, @prog) = @ARGV;
my $p = fork;
defined $p or die "capped: fork: $!\n";
if (!$p) {
    setpgrp(0, 0) if $mode eq 'group';
    exec { $prog[0] } @prog or do { print STDERR "capped: $prog[0]: $!\n"; POSIX::_exit(127) };
}
# every process below $p, by parent; stopped first, so that none can fork or be orphaned while it is walked
sub tree {
    my %seen = ($p => 1);
    for my $pass (1 .. 20) {
        my %kids;
        for (`/bin/ps -axo pid=,ppid=`) { my ($c, $pp) = split; push @{ $kids{$pp} }, $c if defined $pp }
        my @todo = keys %seen;
        my $grew = 0;
        while (defined(my $q = shift @todo)) {
            for my $c (@{ $kids{$q} || [] }) { next if $seen{$c}++; $grew = 1; push @todo, $c }
        }
        kill 'STOP', keys %seen;
        last unless $grew;
    }
    return keys %seen;
}
sub stop_all {
    my @all = tree();
    kill 'KILL', -$p if $mode eq 'group';
    kill 'KILL', @all;
    waitpid $p, 0;
}
$SIG{$_} = sub { stop_all(); exit 143 } for qw(INT TERM HUP);
my $t0 = Time::HiRes::time();
while (1) {
    if (waitpid($p, POSIX::WNOHANG()) == $p) { exit($? & 127 ? 128 + ($? & 127) : $? >> 8) }
    if (Time::HiRes::time() - $t0 >= $limit) { stop_all(); print STDERR "capped: killed $prog[0] and all below it after $limit s\n"; exit 142 }
    if (!kill 0, $main) { stop_all(); exit 143 }
    Time::HiRes::sleep(0.02);
}
EOF
capped() { "$PERL" "$H/capped.pl" group $$ 60 "$@"; }
capped_tree() { "$PERL" "$H/capped.pl" tree $$ 60 "$@"; }
now() { "$PERL" -MTime::HiRes=time -e 'printf "%.2f\n", time'; }
expect() {
  _impl=$1 _bin=$2 _want=$3 _max=$4; shift 4
  _t0=$(now); _rc=$(capped sh -c '"$@" >/dev/null 2>&1; echo $?' sh "$_bin" "$@" 2>/dev/null); _t1=$(now)
  _slow=$("$PERL" -e "print(($_t1 - $_t0) > $_max ? 1 : 0)")
  h_assert_eq "$_want" "$_rc" "[timeout:$_impl] $* exits $_want, as GNU timeout(1) does"
  h_assert_eq "0" "$_slow" "[timeout:$_impl] $* finishes within ${_max}s"
}

TO="$SB/timeout"
GTO=""
for g in /opt/pkg/bin/gtimeout /opt/pkg/gnu/bin/timeout /opt/local/bin/gtimeout /usr/local/bin/gtimeout; do
  if [ -x "$g" ]; then GTO="$g"; break; fi
done
h_assert_eq "# platform: macOS-only -- GNU timeout for Mac OS X 10.9, which has none, in its perl 5.16" "$(sed -n 2p "$TO")" "timeout declares its platform"
for impl in shim gnu-oracle; do
  case "$impl" in shim) bin="$TO" ;; *) bin="$GTO" ;; esac
  [ -n "$bin" ] || continue
  expect "$impl" "$bin" 0   15 30 true
  expect "$impl" "$bin" 3   15 30 sh -c 'exit 3'
  expect "$impl" "$bin" 124 15 1 sleep 30
  expect "$impl" "$bin" 124 15 0.5 sleep 30
  n=1; [ "$impl" != shim ] || n=30
  i=0
  while [ "$i" -lt "$n" ]; do expect "$impl" "$bin" 124 2 0.000001 sleep 5; i=$((i+1)); done
  expect "$impl" "$bin" 0   15 1m true
  for long in 3600 4296 2h 999999999; do expect "$impl" "$bin" 0 15 "$long" sleep 2; done
  expect "$impl" "$bin" 124 15 -k 4296 1 sh -c 'trap "" TERM; sleep 4'
  expect "$impl" "$bin" 137 15 -s KILL 1 sleep 30
  expect "$impl" "$bin" 143 15 --preserve-status 1 sleep 30
  expect "$impl" "$bin" 137 15 -k 1 1 sh -c 'trap "" TERM; sleep 30'
  expect "$impl" "$bin" 127 15 30 /nonexistent/command
  expect "$impl" "$bin" 126 15 30 /etc/passwd
  expect "$impl" "$bin" 125 15 bogus true
  rm -f "$H/gc.pid"
  capped "$bin" 1 sh -c 'sleep 30 & echo $! > "$1"; wait' sh "$H/gc.pid" >/dev/null 2>&1 || :
  h_assert_ok test -s "$H/gc.pid"
  gc="$(cat "$H/gc.pid" 2>/dev/null || :)"
  alive=no
  if [ -n "$gc" ]; then
    i=0
    while kill -0 "$gc" 2>/dev/null && [ "$i" -lt 10 ]; do /bin/sleep 1; i=$((i+1)); done
    if kill -0 "$gc" 2>/dev/null; then alive=yes; kill "$gc" 2>/dev/null || :; fi
  fi
  h_assert_eq "no" "$alive" "[timeout:$impl] the command's whole process group is signalled"
  h_assert_eq "" "$(capped "$bin" 5 true 2>&1)" "[timeout:$impl] a run that succeeds prints nothing of its own"
  h_assert_eq "" "$(capped "$bin" 1 sleep 5 2>&1 || :)" "[timeout:$impl] a run that times out prints nothing of its own"
done

SS="$SB/setsid"
h_assert_eq "# platform: macOS-only -- util-linux setsid for Mac OS X 10.9, which has none, in its perl 5.16" "$(sed -n 2p "$SS")" "setsid declares its platform"
# platform: Darwin's getsid is syscall 310, and its perl 5.16 has no POSIX::getsid
sid_of_self='printf "%s %s %s\n" "$$" "$(/usr/bin/perl -e "print syscall(310, getppid())")" "$(ps -o pgid= -p $$ | tr -d " ")"'
out="$(capped_tree "$SS" -f -w sh -c "$sid_of_self")"
pid="${out%% *}"
h_assert_eq "$pid $pid $pid" "$out" "setsid -f -w runs the forked command as the leader of a new session and process group"
out="$(capped_tree "$SS" sh -c "$sid_of_self")"
pid="${out%% *}"
h_assert_eq "$pid $pid $pid" "$out" "setsid in place (not a group leader) also leads a new session and process group"
out="$(capped_tree "$PERL" -e 'setpgrp(0, 0); exec @ARGV' "$SS" -w sh -c "$sid_of_self")"
pid="${out%% *}"
h_assert_eq "$pid $pid $pid" "$out" "setsid run as a process group leader forks so the command can lead a new session"
rc=0; capped_tree "$SS" sh -c 'exit 3' || rc=$?
h_assert_eq "3" "$rc" "setsid in place (not a group leader) exits with the command's status"
rc=0; capped_tree "$SS" -f -w sh -c 'exit 5' || rc=$?
h_assert_eq "5" "$rc" "setsid -f -w waits for the forked command and exits with its status"
rc=0; capped_tree "$SS" -f -w sh -c 'kill -TERM $$' || rc=$?
h_assert_eq "143" "$rc" "setsid -f -w exits 128+N when signal N kills the command"
rc=0; capped_tree "$SS" /nonexistent/command 2>/dev/null || rc=$?
h_assert_eq "127" "$rc" "setsid exits 127 when the command is not found"
rc=0; capped_tree "$SS" /etc/passwd 2>/dev/null || rc=$?
h_assert_eq "126" "$rc" "setsid exits 126 when the command cannot run"
rc=0; capped_tree "$SS" -f -w /nonexistent/command 2>/dev/null || rc=$?
h_assert_eq "127" "$rc" "setsid -f -w exits 127 when the forked command is not found"
rc=0; err="$(capped_tree "$SS" 2>&1)" || rc=$?
h_assert_eq "1" "$rc" "setsid with no command fails"
h_assert_contains "$err" "usage: setsid" "setsid with no command prints its usage"
rc=0; err="$(capped_tree "$SS" -c true 2>&1)" || rc=$?
h_assert_eq "1" "$rc" "setsid -c is not supported"
h_assert_contains "$err" "-c" "setsid -c says what it does not support"
rc=0; err="$(capped_tree "$SS" -x true 2>&1)" || rc=$?
h_assert_eq "1" "$rc" "setsid rejects an unknown option"
h_assert_eq "ran" "$(capped_tree "$SS" -- sh -c 'echo ran')" "setsid -- ends its options"
rm -f "$H/detached"
t0=$(now)
out="$(capped_tree "$SS" -f sh -c 'sleep 2; echo "$$" > "$1"' sh "$H/detached" </dev/null >/dev/null 2>&1; echo "rc=$?")"
t1=$(now)
h_assert_eq "rc=0" "$out" "setsid -f exits 0 at once"
h_assert_eq "0" "$("$PERL" -e "print(($t1 - $t0) > 1.5 ? 1 : 0)")" "setsid -f does not wait for the command"
h_assert_fails test -e "$H/detached"
i=0
while [ ! -s "$H/detached" ] && [ "$i" -lt 10 ]; do /bin/sleep 1; i=$((i+1)); done
h_assert_ok test -s "$H/detached"
h_assert_eq "" "$(capped_tree "$SS" -f true 2>&1)" "setsid -f prints nothing of its own"

h_done
