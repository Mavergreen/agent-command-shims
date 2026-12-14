#!/bin/sh
# platform: macOS-only -- the shims give an agent's Bash tool on Mac OS X 10.9 the GNU and modern-macOS behaviors its tools lack
#   Each case states the expected output; when pkgsrc's GNU tool is installed, it is checked against that too.
#   usage: tests/shims-test.sh
#          Its helpers:
#          arrives TOOL LABEL ARGS...: a writer that sends a line, then another 3 s later: the shim passes the first
#            on as it comes, not after 64 KB or the end of its input (so `ping host | head --lines=3` ends)
#          under_tmp PATH: yes if PATH is absolute and its directory is the one 10.9's mktemp -t picks for $H/tmp/
#          envcase WANT RC LABEL ARGS...: env ARGS, with A=a B=b and $ENVX added to the environment, prints WANT and exits RC
set -eu
. "$(dirname "$0")/lib/harness.sh"
h_setup
SB="$H_REPO/tree/bin"
NL='
'
mkdir -p "$H/w"
cd "$H/w"

gnu() {
  for _g in "/opt/pkg/bin/g$1" "/opt/pkg/gnu/bin/$1"; do
    if [ -x "$_g" ]; then printf '%s\n' "$_g"; return 0; fi
  done
}
same() {
  _st=$1 _si=$2 _sw=$3 _sl=$4; shift 4
  _so="$(set +e; printf '%s' "$_si" | "$SB/$_st" "$@" 2>&1; echo "rc=$?")"
  h_assert_eq "$_sw" "$_so" "$_st shim: $_sl"
  _sg="$(gnu "$_st")"
  if [ -n "$_sg" ]; then
    _so="$(set +e; printf '%s' "$_si" | "$_sg" "$@" 2>&1; echo "rc=$?")"
    h_assert_eq "$_sw" "$_so" "GNU $_st oracle: $_sl"
  fi
}
shim() {
  _st=$1 _si=$2 _sw=$3 _sl=$4; shift 4
  _so="$(set +e; printf '%s' "$_si" | "$SB/$_st" "$@" 2>&1; echo "rc=$?")"
  h_assert_eq "$_sw" "$_so" "$_st shim: $_sl"
}
platform() { h_assert_eq "# platform: macOS-only -- $2" "$(sed -n 2p "$SB/$1")" "$1 declares its platform"; }

platform base64 "Mac OS X 10.9's base64 decodes with -D; its -d means debug, and re-encodes"
same base64 'hi' "aGk=${NL}rc=0" "encodes"
same base64 'aGkK' "hi${NL}rc=0" "-d decodes" -d # portability-ok: tests the shim's GNU -d
same base64 'aGkK' "hi${NL}rc=0" "--decode decodes" --decode
shim base64 'aGkK' "hi${NL}rc=0" "-D still decodes" -D
same base64 "aGVsbG8gd29y${NL}bGQK${NL}" "hello world${NL}rc=0" "-d decodes input wrapped across lines" -d # portability-ok: tests the shim's GNU -d
printf 'aGkK' > b64
same base64 '' "hi${NL}rc=0" "-d FILE decodes the file" -d b64 # portability-ok: tests the shim's GNU -d
same base64 'aGkK' "hi${NL}rc=0" "-d - decodes stdin" -d - # portability-ok: tests the shim's GNU -d
same base64 'abcdefghij' "YWJj${NL}ZGVm${NL}Z2hp${NL}ag==${NL}rc=0" "-w N wraps at N" -w 4
same base64 'abcdefghij' "YWJj${NL}ZGVm${NL}Z2hp${NL}ag==${NL}rc=0" "--wrap=N wraps at N" --wrap=4
same base64 'abcdefghijkl' "YWJj${NL}ZGVm${NL}Z2hp${NL}amts${NL}rc=0" "-w N with an exact multiple" -w 4
same base64 'abcdefghij' "YWJjZGVmZ2hpag==rc=0" "-w 0 does not wrap, or end the line" -w 0
same base64 'abcdefghij' "YWJjZGVmZ2hpag==rc=0" "-w0 does not wrap" -w0
printf 'abcdefghij' > b64w
same base64 '' "YWJjZGVmZ2hpag==rc=0" "-w 0 FILE encodes the file" -w 0 b64w
shim base64 '' "base64: nonexistent: No such file or directory${NL}rc=1" "-d with a missing file fails" -d nonexistent # portability-ok: tests the shim's GNU -d
shim base64 '' "hi${NL}rc=0" "-d -i FILE decodes, with 10.9's -i" -d -i b64 # portability-ok: tests the shim's GNU -d
shim base64 'aGkK' "rc=0" "-d -o FILE decodes into FILE, with 10.9's -o" -d -o b64out # portability-ok: tests the shim's GNU -d
h_assert_eq "hi" "$(cat b64out)" "base64 shim: -d -o FILE wrote FILE" # portability-ok: tests the shim's GNU -d

platform paste "Mac OS X 10.9's paste needs a file operand, where GNU reads stdin"
same paste "a${NL}b${NL}c${NL}" "a,b,c${NL}rc=0" "-sd, with no file reads stdin" -sd,
same paste "a${NL}b${NL}c${NL}" "a+b+c${NL}rc=0" "-s -d + with no file reads stdin" -s -d +
same paste "a${NL}b${NL}" "a${NL}b${NL}rc=0" "no options and no file reads stdin"
printf '1\n2\n' > p1
same paste "x${NL}y${NL}" "1	x${NL}2	y${NL}rc=0" "file operands pass through" p1 -
same paste "" "1,2${NL}rc=0" "-s -d, FILE passes through" -s -d, p1

platform xargs "Mac OS X 10.9's xargs has no -r; it already skips the command when input is empty"
same xargs "" "rc=0" "-r with empty input runs nothing" -r echo RAN
same xargs "a b${NL}" "RAN a b${NL}rc=0" "-r with input runs the command" -r echo RAN
same xargs "" "rc=0" "--no-run-if-empty with empty input runs nothing" --no-run-if-empty echo RAN
same xargs "a b${NL}" "RAN a${NL}RAN b${NL}rc=0" "-r combines with -n 1" -r -n 1 echo RAN
same xargs "a b${NL}" "RAN a${NL}RAN b${NL}rc=0" "-rn1 combines" -rn1 echo RAN
same xargs "a${NL}" "-r a${NL}rc=0" "an -r after the command is the command's" echo -r
same xargs "a${NL}" "a${NL}rc=0" "no options passes through" echo

platform tac "Mac OS X 10.9 has no tac"
same tac "1${NL}2${NL}3${NL}" "3${NL}2${NL}1${NL}rc=0" "reverses stdin"
same tac "1${NL}2${NL}3" "32${NL}1${NL}rc=0" "a last line without a newline comes first, as GNU does"
printf 'a\nb\n' > t1; printf 'c\nd\n' > t2
same tac "" "b${NL}a${NL}d${NL}c${NL}rc=0" "reverses each file in turn" t1 t2
same tac "x${NL}y${NL}" "b${NL}a${NL}y${NL}x${NL}rc=0" "- is stdin" t1 -
same tac "" "rc=0" "an empty input gives nothing"
shim tac "" "tac: nonexistent: No such file or directory${NL}rc=1" "a missing file fails" nonexistent
shim tac "" "tac: -s is not supported${NL}rc=1" "options are refused" -s x

platform readlink "Mac OS X 10.9's readlink has no -f, -e or -m"
W="$H/w"
mkdir -p "$W/d/sub"
: > "$W/d/file"
ln -s d/file "$W/lf"
ln -s ../../d "$W/d/sub/up"
ln -s lf "$W/l2"
ln -s loop1 "$W/loop2"; ln -s loop2 "$W/loop1"
ln -s nowhere "$W/dangling"
same readlink "" "$W/d/file${NL}rc=0" "-f follows a chain of links" -f l2
same readlink "" "$W/d/file${NL}rc=0" "-f resolves .. after a link" -f d/sub/up/sub/../file
same readlink "" "$W/d/new${NL}rc=0" "-f allows a missing last component" -f d/new
same readlink "" "$W/nowhere${NL}rc=0" "-f follows a dangling link to its missing target" -f dangling
same readlink "" "rc=1" "-f fails quietly on a missing directory" -f nodir/new
same readlink "" "rc=1" "-e fails on a missing last component" -e d/new
same readlink "" "$W/d/file${NL}rc=0" "-e resolves an existing path" -e lf
same readlink "" "$W/nodir/new${NL}rc=0" "-m needs nothing to exist" -m nodir/new
same readlink "" "$W/d${NL}rc=0" "-f on a directory, trailing slash" -f d/
same readlink "" "/${NL}rc=0" "-f /" -f /
same readlink "" "rc=1" "-f fails on a loop" -f loop1
same readlink "" "$W/d/filerc=0" "-n -f prints no newline" -n -f lf
same readlink "" "$W/d/file${NL}$W/d${NL}rc=0" "-f takes several files" -f lf d
same readlink "" "d/file${NL}rc=0" "no option prints the link itself" lf
same readlink "" "rc=1" "no option on a non-link fails" d/file

platform realpath "Mac OS X 10.9 has no realpath"
same realpath "" "$W/d/file${NL}rc=0" "follows links" l2
same realpath "" "$W/d/new${NL}rc=0" "allows a missing last component" d/new
same realpath "" "$W/lf${NL}rc=0" "-s does not follow links" -s lf
same realpath "" "$W/d/file${NL}rc=0" "-e resolves an existing path" -e lf
same realpath "" "$W/nodir/new${NL}rc=0" "-m needs nothing to exist" -m nodir/new
same realpath "" "rc=1" "-q fails quietly" -q nodir/new
same realpath "" "$W${NL}rc=0" "." .
shim realpath "" "realpath: nodir/new: No such file or directory${NL}rc=1" "a missing directory fails" nodir/new
shim realpath "" "realpath: d/new: No such file or directory${NL}rc=1" "-e fails on a missing last component" -e d/new
shim realpath "" "realpath: loop1: Too many levels of symbolic links${NL}rc=1" "a loop fails" loop1
shim realpath "" "realpath: d/file/x: Not a directory${NL}rc=1" "a file used as a directory fails" d/file/x
shim realpath "" "realpath: missing operand${NL}rc=1" "no operand fails"
shim realpath "" "$W/d/file${NL}realpath: nodir/x: No such file or directory${NL}$W/d${NL}rc=1" "carries on after a failure" lf nodir/x d

platform head "Mac OS X 10.9's head refuses a count of 0, a negative count, and GNU's long options"
L4="1${NL}2${NL}3${NL}4${NL}"
same head "$L4" "rc=0" "-0 prints nothing" -0
same head "$L4" "rc=0" "-n 0 prints nothing" -n 0
same head "$L4" "rc=0" "-c 0 prints nothing" -c 0
same head "$L4" "1${NL}2${NL}rc=0" "-n -2 prints all but the last 2 lines" -n -2
same head "$L4" "1${NL}2${NL}rc=0" "-n-2 prints all but the last 2 lines" -n-2
same head "1${NL}2" "1${NL}rc=0" "-n -1 with no final newline" -n -1
same head "abcdef" "abcdrc=0" "-c -2 prints all but the last 2 bytes" -c -2
same head "$L4" "rc=0" "-n -9 of a shorter input prints nothing" -n -9
same head "$L4" "1${NL}rc=0" "--lines=1" --lines=1
same head "$L4" "1${NL}rc=0" "--lines 1" --lines 1
same head "$L4" "1${NL}2rc=0" "--bytes=3" --bytes=3
printf '1\n2\n' > h1; printf '3\n4\n' > h2
same head "" "==> h1 <==${NL}${NL}==> h2 <==${NL}rc=0" "-0 with two files prints their headers" -0 h1 h2
same head "" "==> h1 <==${NL}1${NL}${NL}==> h2 <==${NL}3${NL}rc=0" "-n -1 with two files" -n -1 h1 h2
same head "" "1${NL}3${NL}rc=0" "-q drops the headers" -q -n 1 h1 h2
same head "" "==> h1 <==${NL}1${NL}rc=0" "-v adds a header" -v -n 1 h1
shim head "x${NL}" "==> standard input <==${NL}x${NL}rc=0" "-v names stdin" -v -n 1
# platform: GNU coreutils 9.12 quotes the name, ==> 'standard input' <==; older GNU heads, and the shim, do not
_sg="$(gnu head)"
if [ -n "$_sg" ]; then
  _so="$(set +e; printf 'x\n' | "$_sg" -v -n 1 2>&1; echo "rc=$?")"
  case "$_so" in "==> 'standard input' <==${NL}x${NL}rc=0") _so="==> standard input <==${NL}x${NL}rc=0" ;; esac
  h_assert_eq "==> standard input <==${NL}x${NL}rc=0" "$_so" "GNU head oracle: -v names stdin, quoted or not"
fi
same head "$L4" "1${NL}2${NL}rc=0" "-2 passes through" -2
same head "$L4" "1${NL}2${NL}3${NL}rc=0" "-n 3 passes through" -n 3
shim head "" "head: nonexistent: No such file or directory${NL}rc=1" "-n -1 with a missing file fails" -n -1 nonexistent

platform cat "Mac OS X 10.9's cat has no -A, -E or -T, and no long options"
CI="$(printf 'a\tb\001\177\n\n\n\200\233\377c\nlast')"
SHOWN="a^Ib^A^?\$${NL}\$${NL}\$${NL}M-^@M-^[M-^?c\$${NL}last"
same cat "$CI" "${SHOWN}rc=0" "-A shows everything" -A
same cat "$CI" "${SHOWN}rc=0" "--show-all" --show-all
same cat "$CI" "${SHOWN}rc=0" "-vET" -vET
same cat "$CI" "$(printf 'a\tb\001\177$\n$\n$\n\200\233\377c$\nlast')rc=0" "-E marks line ends only" -E
same cat "$CI" "$(printf 'a^Ib\001\177\n\n\n\200\233\377c\nlast')rc=0" "-T shows tabs only" -T
same cat "$CI" "     1	a^Ib^A^?\$${NL}     2	\$${NL}     3	\$${NL}     4	M-^@M-^[M-^?c\$${NL}     5	lastrc=0" "-nA numbers every line" -nA
same cat "$CI" "     1	a^Ib^A^?\$${NL}\$${NL}\$${NL}     2	M-^@M-^[M-^?c\$${NL}     3	lastrc=0" "-bA numbers non-blank lines" -bA
same cat "$CI" "a^Ib^A^?\$${NL}\$${NL}M-^@M-^[M-^?c\$${NL}lastrc=0" "-sA squeezes blank lines" -sA
same cat "$CI" "a^Ib^A^?\$${NL}\$${NL}M-^@M-^[M-^?c\$${NL}lastrc=0" "--squeeze-blank --show-all" --squeeze-blank --show-all
same cat "x${NL}" "     1	x\$${NL}rc=0" "--number --show-ends" --number --show-ends
printf 'one\n' > c1
same cat "two${NL}" "one\$${NL}two\$${NL}rc=0" "-E FILE - reads both in turn" -E c1 -
same cat "x${NL}" "x${NL}rc=0" "no options passes through"
same cat "x${NL}" "     1	x${NL}rc=0" "-n passes through" -n
same cat "" "     1	one${NL}rc=0" "an option after a file, as GNU allows" c1 -n
same cat "$CI" "${SHOWN}rc=0" "-vet shows byte 0377 as M-^?, where 10.9's passes it through" -vet
shim cat "" "cat: nonexistent: No such file or directory${NL}rc=1" "-A with a missing file fails" -A nonexistent

platform uniq "Mac OS X 10.9's uniq has no -w, -D or long options"
UI="abc1${NL}abc2${NL}abd${NL}xyz${NL}XYZ${NL}"
same uniq "$UI" "      2 abc1${NL}      1 abd${NL}      1 xyz${NL}      1 XYZ${NL}rc=0" "-c -w3 compares 3 characters" -c -w3
same uniq "$UI" "      2 abc1${NL}      1 abd${NL}      1 xyz${NL}      1 XYZ${NL}rc=0" "-c -w 3" -c -w 3
same uniq "$UI" "abc1${NL}rc=0" "-d -w3" -d -w3
same uniq "$UI" "abd${NL}xyz${NL}XYZ${NL}rc=0" "-u -w3" -u -w3
same uniq "$UI" "abc1${NL}abd${NL}xyz${NL}rc=0" "-i -w3" -i -w3
same uniq "$UI" "abc1${NL}abc2${NL}rc=0" "-D -w3 prints every duplicate" -D -w3
same uniq "$UI" "abc1${NL}abc2${NL}rc=0" "--all-repeated -w3" --all-repeated -w3
same uniq "a x1${NL}b x2${NL}c y${NL}" "a x1${NL}c y${NL}rc=0" "-f 1 -s 1 -w 1 skips a field, then a character" -f 1 -s 1 -w 1
same uniq "za1${NL}qa2${NL}" "za1${NL}rc=0" "-s 1 -w 1 skips a character first" -s 1 -w 1
same uniq "$UI" "abc1${NL}abc2${NL}abd${NL}xyz${NL}XYZ${NL}rc=0" "no options passes through"
same uniq "a${NL}a${NL}b${NL}" "a${NL}rc=0" "-d passes through" -d
printf 'abc1\nabc2\n' > u1
same uniq "" "abc1${NL}rc=0" "-w3 INPUT" -w3 u1
same uniq "" "rc=0" "-w3 INPUT OUTPUT writes OUTPUT" -w3 u1 u2
h_assert_eq "abc1" "$(cat u2)" "uniq shim: -w3 INPUT OUTPUT wrote OUTPUT"

platform date "Mac OS X 10.9's date -r takes seconds, not GNU's file, and has no -d"
: > dt
touch -t 200102030405.06 dt
want="$(TZ=UTC0 /bin/date -r "$(stat -f %m dt)" +%Y-%m-%dT%H:%M:%S)"
same date "" "$want${NL}rc=0" "-r FILE gives the file's time" -u -r dt +%Y-%m-%dT%H:%M:%S
same date "" "1970-01-02${NL}rc=0" "-d @SECONDS" -u -d @86400 +%Y-%m-%d
same date "" "1970-01-02${NL}rc=0" "--date=@SECONDS" -u --date=@86400 +%Y-%m-%d
shim date "" "1970-01-02${NL}rc=0" "-r SECONDS, 10.9's own, is unchanged" -u -r 86400 +%Y-%m-%d
shim date "" "date: nonexistent: No such file or directory${NL}rc=1" "-r with a missing file fails" -r nonexistent

platform sort "Mac OS X 10.9's sort is GNU coreutils 5.93, without -V or -h"
LC_ALL=C; export LC_ALL
same sort "1.10${NL}1.2${NL}1.9${NL}" "1.2${NL}1.9${NL}1.10${NL}rc=0" "-V orders version numbers" -V
same sort "1.10${NL}1.2${NL}1.9${NL}" "1.2${NL}1.9${NL}1.10${NL}rc=0" "--version-sort" --version-sort
same sort "1.10${NL}1.2${NL}1.9${NL}" "1.10${NL}1.9${NL}1.2${NL}rc=0" "-Vr reverses" -Vr
same sort "v1.10.0${NL}v1.2.0-rc1${NL}v1.2.0${NL}" "v1.2.0${NL}v1.2.0-rc1${NL}v1.10.0${NL}rc=0" "-V: a release before its -rc suffix" -V
same sort "1.0${NL}1.0~rc1${NL}0.9${NL}" "0.9${NL}1.0~rc1${NL}1.0${NL}rc=0" "-V: ~ sorts before the release" -V
same sort "b${NL}.b${NL}a${NL}.a${NL}" ".a${NL}.b${NL}a${NL}b${NL}rc=0" "-V: hidden names first" -V
same sort "foo-1.10.tar.gz${NL}foo-1.9.tar.gz${NL}foo-1.9.zip${NL}" "foo-1.9.tar.gz${NL}foo-1.9.zip${NL}foo-1.10.tar.gz${NL}rc=0" "-V: file suffixes compare last" -V
same sort "a10${NL}a9${NL}a${NL}b1${NL}" "a${NL}a9${NL}a10${NL}b1${NL}rc=0" "-V: letters and numbers" -V
same sort "cctools-1010.6${NL}cctools-986${NL}cctools-1009.2${NL}" "cctools-986${NL}cctools-1009.2${NL}cctools-1010.6${NL}rc=0" "-t- -k2 -V, as for git tags" -t- -k2 -V
same sort "b 1.10${NL}a 1.9${NL}" "a 1.9${NL}b 1.10${NL}rc=0" "-k2,2V" -k2,2V
same sort "b 1.10${NL}a 1.9${NL}" "a 1.9${NL}b 1.10${NL}rc=0" "-k 2,2V" -k 2,2V
same sort "x 1.10 z${NL}x 1.9 a${NL}" "x 1.9 a${NL}x 1.10 z${NL}rc=0" "-k2,2V ignores the rest of the line" -k2,2V
same sort "1.00${NL}1.0${NL}2${NL}" "1.00${NL}2${NL}rc=0" "-V -u keeps the first of equal versions" -V -u
same sort "1.00${NL}1.0${NL}" "1.0${NL}1.00${NL}rc=0" "-V breaks ties on the whole line" -V
same sort "b 1${NL}a 1${NL}" "b 1${NL}a 1${NL}rc=0" "-s -k2,2V keeps input order for ties" -s -k2,2V
same sort "10K${NL}2M${NL}512${NL}1G${NL}" "512${NL}10K${NL}2M${NL}1G${NL}rc=0" "-h orders human sizes" -h
same sort "10K${NL}2M${NL}512${NL}1G${NL}" "512${NL}10K${NL}2M${NL}1G${NL}rc=0" "--human-numeric-sort" --human-numeric-sort
same sort "4.0K	foo${NL}1.5M	bar${NL}12K	baz${NL}" "4.0K	foo${NL}12K	baz${NL}1.5M	bar${NL}rc=0" "-h on du -sh output" -h
same sort "4.0K	foo${NL}1.5M	bar${NL}12K	baz${NL}" "1.5M	bar${NL}12K	baz${NL}4.0K	foo${NL}rc=0" "-hr" -hr
same sort "1${NL}-1K${NL}-2${NL}" "-1K${NL}-2${NL}1${NL}rc=0" "-h with negatives" -h
same sort "x 2K${NL}y 1M${NL}z 3${NL}" "z 3${NL}x 2K${NL}y 1M${NL}rc=0" "-k2,2h" -k2,2h
same sort "b,2,1.10${NL}a,1,1.9${NL}a,1,1.10${NL}" "a,1,1.9${NL}a,1,1.10${NL}b,2,1.10${NL}rc=0" "-t, -k1,1 -k3,3V: several keys" -t, -k1,1 -k3,3V
same sort "B${NL}a${NL}1.2${NL}" "1.2${NL}a${NL}B${NL}rc=0" "-f -V" -f -V
printf '1.10\n1.9\n' > s1
same sort "" "rc=0" "-V -o FILE writes FILE" -V -o s2 s1
h_assert_eq "1.9${NL}1.10" "$(cat s2)" "sort shim: -V -o FILE wrote FILE"
same sort "" "1.9${NL}1.10${NL}rc=0" "-V FILE" -V s1
same sort "1.10${NL}1.9" "1.9${NL}1.10${NL}rc=0" "-V ends a last line that had no newline" -V
same sort "b${NL}a${NL}" "a${NL}b${NL}rc=0" "no -V or -h passes through"
same sort "10${NL}9${NL}" "9${NL}10${NL}rc=0" "-n passes through" -n
shim sort "" "sort: nonexistent: No such file or directory${NL}rc=2" "-V with a missing file fails" -V nonexistent
unset LC_ALL

platform sed "Mac OS X 10.9's sed has no -r, GNU's -i without a suffix, N,+M addresses or long options"
L5="1${NL}2${NL}3${NL}4${NL}5${NL}"
fresh() { rm -rf ed; mkdir ed; printf 'a1\na2\n' > ed/f; }
inplace() { printf '%s|' "$(cat ed/f | tr '\n' ' ')"; (cd ed && ls | tr '\n' ' '); }
for impl in shim gnu-oracle; do
  case "$impl" in shim) S="$SB/sed" ;; *) S="$(gnu sed)" ;; esac
  [ -n "$S" ] || continue
  fresh; "$S" -i 's/a/b/' ed/f 2>/dev/null || :; h_assert_eq "b1 b2 |f " "$(inplace)" "[sed:$impl] -i SCRIPT FILE edits in place, no backup"
  fresh; "$S" -i -e 's/a/b/' ed/f 2>/dev/null || :; h_assert_eq "b1 b2 |f " "$(inplace)" "[sed:$impl] -i -e SCRIPT FILE leaves no f-e backup"
  fresh; "$S" -i.bak 's/a/b/' ed/f 2>/dev/null || :; h_assert_eq "b1 b2 |f f.bak " "$(inplace)" "[sed:$impl] -i.bak keeps a backup"
  fresh; "$S" -n -i 's/a1/c/p' ed/f 2>/dev/null || :; h_assert_eq "c |f " "$(inplace)" "[sed:$impl] -n -i"
  fresh; "$S" -ni 's/a1/c/p' ed/f 2>/dev/null || :; h_assert_eq "c |f " "$(inplace)" "[sed:$impl] -ni"
  fresh; "$S" -E -i 's/(a)/\1\1/' ed/f 2>/dev/null || :; h_assert_eq "aa1 aa2 |f " "$(inplace)" "[sed:$impl] -E -i"
  fresh; "$S" --in-place 's/a/b/' ed/f 2>/dev/null || :; h_assert_eq "b1 b2 |f " "$(inplace)" "[sed:$impl] --in-place"
  fresh; "$S" --in-place=.orig 's/a/b/' ed/f 2>/dev/null || :; h_assert_eq "b1 b2 |f f.orig " "$(inplace)" "[sed:$impl] --in-place=SUFFIX"
  fresh; "$S" 's/a/b/' -i ed/f 2>/dev/null || :; h_assert_eq "b1 b2 |f " "$(inplace)" "[sed:$impl] -i after the script"
done
fresh; "$SB/sed" -i '' 's/a/b/' ed/f 2>/dev/null || :; h_assert_eq "b1 b2 |f " "$(inplace)" "sed shim: 10.9's -i '' still works"
fresh; "$SB/sed" -i .bak 's/a/b/' ed/f 2>/dev/null || :; h_assert_eq "b1 b2 |f f.bak " "$(inplace)" "sed shim: 10.9's -i .bak still works"
fresh; "$SB/sed" -i '' -e 's/a/b/' ed/f 2>/dev/null || :; h_assert_eq "b1 b2 |f " "$(inplace)" "sed shim: 10.9's -i '' -e still works"
same sed "$L5" "2${NL}3${NL}rc=0" "-n 'N,+M p'" -n '2,+1p'
same sed "$L5" "2${NL}3${NL}5${NL}rc=0" "-n 'N,+Mp;Np'" -n '2,+1p;5p'
same sed "$L5" "1${NL}4${NL}5${NL}rc=0" "-e 'N,+Md'" -e '2,+1d'
same sed "$L5" "1${NL}4${NL}5${NL}rc=0" "--expression='N,+Md'" --expression='2,+1d'
same sed "aa${NL}" "X${NL}rc=0" "-r is -E" -r 's/(a)+/X/'
same sed "aa${NL}" "X${NL}rc=0" "--regexp-extended" --regexp-extended 's/(a)+/X/'
same sed "aa${NL}" "X${NL}rc=0" "-nr" -nr 's/(a)+/X/p'
same sed "$L5" "2${NL}rc=0" "--quiet" --quiet 2p
same sed "$L5" "2${NL}rc=0" "--silent" --silent 2p
same sed "$L5" "2${NL}rc=0" "-u is accepted" -u -n 2p
printf 'one\n' > sf
same sed "" "ONE${NL}rc=0" "an option after the file, as GNU allows" 's/one/ONE/' sf
same sed "" "ONE${NL}rc=0" "--expression=SCRIPT FILE" --expression=s/one/ONE/ sf
same sed "$L5" "2${NL}rc=0" "-n Np passes through" -n 2p
same sed "aa${NL}" "X${NL}rc=0" "-E passes through" -E 's/(a)+/X/'
same sed "a,+1${NL}" "b,+1${NL}rc=0" "a ,+ inside a substitution is left alone" 's/a,+1/b,+1/'

/usr/bin/perl -e 'print "a" x 100000, "\nb\nc\n"' > long
h_assert_eq "100003 b" "$("$SB/head" --lines=2 long | wc -c | tr -d ' ') $("$SB/head" --lines=2 long | tail -n 1)" "head shim: --lines=2 prints a 100000-byte line whole, then the next"
h_assert_eq 100001 "$("$SB/head" -q -n 1 long | wc -c | tr -d ' ')" "head shim: -q -n 1 stops at the end of a 100000-byte line"
h_assert_eq "100029 3" "$("$SB/cat" -nE long | wc -c | tr -d ' ') $("$SB/cat" -nE long | grep -c '^     [0-9]	')" "cat shim: -nE numbers a 100000-byte line once"
/usr/bin/perl -e 'print map { chr(($_ * 7 + 3) % 256) } 0 .. 199999' > bin
/usr/bin/base64 -b 7 -i bin | sed '/^$/d' > bin.b7
"$SB/base64" -w 7 bin > bin.w7
h_assert_eq "" "$(cmp bin.b7 bin.w7 2>&1)" "base64 shim: -w 7 of 200000 bytes wraps across reads as 10.9's -b 7 does"
"$SB/base64" -d bin.b7 > bin.d # portability-ok: tests the shim's GNU -d
h_assert_eq "" "$(cmp bin bin.d 2>&1)" "base64 shim: -d of 200000 bytes wrapped at 7 decodes them across reads" # portability-ok: the message names the shim's GNU -d
h_assert_eq "$(/usr/bin/base64 -i bin | tr -d '\n')" "$("$SB/base64" -w 0 bin)" "base64 shim: -w 0 of 200000 bytes matches 10.9's"
same tac "${NL}a${NL}" "a${NL}${NL}rc=0" "an empty first line comes last"
same uniq "a${NL}a${NL}a${NL}b${NL}" "a${NL}a${NL}a${NL}rc=0" "-D prints all three lines of a group" -D
same uniq "a${NL}a${NL}a${NL}b${NL}" "      3 a${NL}      1 b${NL}rc=0" "--count counts a group of three" --count
arrives() {
  _at=$1 _al=$2; shift 2
  _ao="$( (echo a; sleep 3; echo b) | /usr/bin/perl -e 'alarm 10; exec @ARGV' "$SB/$_at" "$@" 2>&1 | /usr/bin/perl -MTime::HiRes=time -e 'my $t = time; alarm 10; sysread(STDIN, my $c, 1); print time - $t < 1.5 ? "soon" : "late"')"
  h_assert_eq soon "$_ao" "$_at shim: $_al: the first line comes as it is written"
}
arrives head "--lines=2" --lines=2
arrives head "plain"
arrives head "-n 2" -n 2
arrives head "-2" -2
arrives head "-q -n 2" -q -n 2
arrives head "--bytes=100" --bytes=100
arrives cat "-E" -E
arrives cat "-A" -A
arrives cat "--number" --number

for f in base64 cat date env head mktemp paste readlink realpath sed setsid sort tac timeout uniq xargs; do h_assert_ok test -x "$SB/$f"; done

platform mktemp "Mac OS X 10.9's mktemp fails without a template, where 10.11 and later default to -t tmp"
mkdir -p "$H/tmp"
_probe="$(TMPDIR="$H/tmp/" /usr/bin/mktemp -t probe)"
REFDIR="$(cd "$(dirname "$_probe")" && pwd -P)"
rm -f "$_probe"
under_tmp() {
  case "$1" in /*) ;; *) echo no; return ;; esac
  _ud="$(cd "$(dirname "$1")" 2>/dev/null && pwd -P)" || _ud=
  if [ "$_ud" = "$REFDIR" ]; then echo yes; else echo no; fi
}
M="$SB/mktemp"
for args in "-d" "" "-q" "-dq" "-d -q" "-u"; do
  rc=0
  # shellcheck disable=SC2086
  out="$(TMPDIR="$H/tmp/" "$M" $args 2>&1)" || rc=$?
  h_assert_eq "0" "$rc" "mktemp shim: ${args:-(no args)} succeeds with no template"
  h_assert_eq "yes" "$(under_tmp "$out")" "mktemp shim: ${args:-(no args)} gives a path in the directory the host mktemp -t picks: $out"
  case "$(basename "$out")" in tmp.*) n=yes ;; *) n=no ;; esac
  h_assert_eq "yes" "$n" "mktemp shim: ${args:-(no args)} names it tmp.*, as modern macOS does: $out"
done
out="$(TMPDIR="$H/tmp/" "$M" -d)"
h_assert_ok test -d "$out"
out="$(TMPDIR="$H/tmp/" "$M")"
h_assert_ok test -f "$out"
rc=0; out="$(/usr/bin/env -i PATH=/usr/bin:/bin "$M" -d 2>&1)" || rc=$?
h_assert_eq "0" "$rc" "mktemp shim: -d with TMPDIR unset succeeds"
case "$out" in /*/tmp.*) n=yes ;; *) n=no ;; esac
h_assert_eq "yes" "$n" "mktemp shim: -d with TMPDIR unset names an absolute tmp.* path: $out"
h_assert_ok test -d "$out"
[ ! -d "$out" ] || rmdir "$out"
out="$("$M" -d "$H/tmp/explicit.XXXXXX")"
case "$out" in "$H/tmp/explicit."*) n=yes ;; *) n=no ;; esac
h_assert_eq "yes" "$n" "mktemp shim: an explicit template is passed through: $out"
out="$(TMPDIR="$H/tmp/" "$M" -t mine)"
case "$(basename "$out")" in mine.*) n=yes ;; *) n=no ;; esac
h_assert_eq "yes" "$n" "mktemp shim: -t prefix is passed through: $out"
out="$(TMPDIR="$H/tmp/" "$M" -dt mine)"
h_assert_ok test -d "$out"
case "$(basename "$out")" in mine.*) n=yes ;; *) n=no ;; esac
h_assert_eq "yes" "$n" "mktemp shim: -dt prefix is passed through: $out"
h_assert_fails sh -c '"$@" 2>/dev/null' sh "$M" -d "$H/tmp/nonexistent-parent/x.XXXXXX"

platform env "Mac OS X 10.9's env has no -u; this takes -i, -u NAME, -uNAME and --unset[=]NAME, then"
GENV=/opt/pkg/bin/genv
envrun() {
  _rc=0
  # shellcheck disable=SC2086
  _out="$(A=a B=b /usr/bin/env ${ENVX-} "$@" 2>&1)" || _rc=$?
}
envcase() {
  _want=$1 _wrc=$2 _label=$3; shift 3
  envrun "$SB/env" "$@"
  h_assert_eq "$_want" "$_out" "env shim: $_label"
  h_assert_eq "$_wrc" "$_rc" "env shim: $_label exits $_wrc"
  if [ -x "$GENV" ]; then
    envrun "$GENV" "$@"
    h_assert_eq "$_want" "$_out" "GNU env oracle: $_label"
    h_assert_eq "$_wrc" "$_rc" "GNU env oracle: $_label exits $_wrc"
  fi
}
envcase unset 0 "-u A" -u A sh -c 'echo ${A-unset}'
envcase unset 0 "-uA" -uA sh -c 'echo ${A-unset}'
envcase unset 0 "--unset=A" --unset=A sh -c 'echo ${A-unset}'
envcase unset 0 "--unset A" --unset A sh -c 'echo ${A-unset}'
envcase "unset unset" 0 "-u A -u B" -u A -u B sh -c 'echo ${A-unset} ${B-unset}'
envcase "unset b" 0 "-u A leaves B" -u A sh -c 'echo ${A-unset} ${B-unset}'
envcase "" 0 "-u NOPE" -u NOPE true
envcase unset1 0 "-u A -i B=1" -u A -i B=1 sh -c 'echo ${A-unset}$B'
envcase unset1 0 "-i -u A B=1" -i -u A B=1 sh -c 'echo ${A-unset}$B'
envcase unset1 0 "-u A B=1" -u A B=1 sh -c 'echo ${A-unset}$B'
envcase "" 0 "--" -- true
envcase a 0 "-- then a utility" -- sh -c 'echo ${A-unset}'
envcase "" 3 "the utility's status" -u A sh -c 'exit 3'
envcase unset 0 "-i -u __cc_i still clears the environment" -i -u __cc_i sh -c 'echo ${A-unset}'
envcase "unset unset" 0 "the shim's own state never reaches the command" -u A sh -c 'echo ${__cc_i-unset} ${__cc_u-unset}'
ENVX="__cc_i=1 __cc_u=2"
envcase "1 2" 0 "inherited __cc_i and __cc_u pass through" sh -c 'echo ${__cc_i-unset} ${__cc_u-unset}'
envcase "1 2 unset" 0 "inherited __cc_i and __cc_u pass through -u A" -u A sh -c 'echo ${__cc_i-unset} ${__cc_u-unset} ${A-unset}'
envcase "unset 2 a" 0 "-u __cc_i unsets only that" -u __cc_i sh -c 'echo ${__cc_i-unset} ${__cc_u-unset} ${A-unset}'
ENVX="UID=5"
envcase "" 1 "-u UID unsets UID quietly" -u UID printenv UID
ENVX=""
envcase "" 1 "-u UID with no UID in the environment is quiet" -u UID printenv UID
ENVX="a.b=1 1z=2"
envcase "" 1 "-u a.b unsets a name sh cannot" -u a.b printenv a.b
envcase "2" 0 "-u a.b leaves 1z" -u a.b printenv 1z
envcase "" 1 "-u 1z unsets a name sh cannot" -u 1z printenv 1z
ENVX=""
for impl in "$SB/env" "$GENV"; do
  [ -x "$impl" ] || continue
  h_assert_eq "x${NL}Q=z${NL}|1" "$(/usr/bin/env "M=x${NL}Q=z" a.b=1 "$impl" -u a.b printenv M; /usr/bin/env "M=x${NL}Q=z" a.b=1 "$impl" -u a.b printenv Q || echo "|$?")" "$impl -u a.b keeps a multi-line value whole"
  for bad in "" "a=b"; do
    envrun "$impl" -u "$bad" true
    h_assert_eq "125" "$_rc" "$impl -u '$bad' fails as GNU env does"
    h_assert_contains "$_out" "cannot unset" "$impl -u '$bad' says it cannot unset"
  done
done
ENVX="OLDPWD=/x PWD=/y _=/z"
for v in OLDPWD:/x PWD:/y _:/z; do
  envcase "${v#*:}" 0 "${v%%:*} passes through as it came" printenv "${v%%:*}"
  envcase "${v#*:}" 0 "${v%%:*} passes through -u A as it came" -u A printenv "${v%%:*}"
done
ENVX=""
for impl in "$SB/env" "$GENV"; do
  [ -x "$impl" ] || continue
  envrun "$impl" -u A
  h_assert_eq "0" "$_rc" "$impl -u A with no utility exits 0"
  case "$NL$_out" in *"${NL}A="*) n=yes ;; *) n=no ;; esac
  h_assert_eq "no" "$n" "$impl -u A with no utility prints the environment without A"
  case "$NL$_out" in *"${NL}B=b$NL"*) n=yes ;; *) n=no ;; esac
  h_assert_eq "yes" "$n" "$impl -u A with no utility prints B"
  h_assert_contains "$NL$_out" "${NL}HOME=" "$impl -u A with no utility prints HOME"
done
many="$(awk 'BEGIN { for (i = 1; i <= 5000; i++) printf "a%d ", i }')"
t0=$(/usr/bin/perl -MTime::HiRes=time -e 'printf "%.2f\n", time')
rc=0
# shellcheck disable=SC2086
/usr/bin/perl -e 'alarm 60; exec @ARGV' "$SB/env" true $many || rc=$?
t1=$(/usr/bin/perl -MTime::HiRes=time -e 'printf "%.2f\n", time')
h_assert_eq "0" "$rc" "env shim: true with 5000 arguments succeeds"
h_assert_eq "0" "$(/usr/bin/perl -e "print(($t1 - $t0) > 10 ? 1 : 0)")" "env shim: true with 5000 arguments takes under 10s, not the minute a quadratic scan took ($t0 to $t1)"
# shellcheck disable=SC2086
h_assert_eq "5000" "$(A=a "$SB/env" -u A sh -c 'echo $#' sh $many)" "env shim: -u passes 5000 arguments through"
# shellcheck disable=SC2086
h_assert_eq "unset 5000" "$(A=a "$SB/env" -i -u A sh -c 'echo ${A-unset} $#' sh $many)" "env shim: -i -u passes 5000 arguments through"

h_done
