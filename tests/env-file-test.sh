#!/bin/sh
# platform: macOS-only -- share/agent-command-shims/env.sh is sourced by agents' shells on Mac OS X 10.9: its sh and
#   bash 3.2, and zsh 5.0.2, whose /etc/zshenv runs path_helper
#   Sources the env file under /bin/sh, /bin/bash, /bin/zsh and /opt/pkg/bin/zsh where present: in sh and bash bare and
#   under set -eu, in zsh bare, under each of KSH_ARRAYS, NO_UNSET, ERR_EXIT, GLOB_SUBST and SH_WORD_SPLIT, under all
#   five, and under emulate sh. Every run is under a 20-second alarm.
#   usage: tests/env-file-test.sh
#          Its helpers:
#          sourced SHELL MODE LABEL BIN_SET BIN TIMES PATH_IN PATH_WANT: in SHELL with MODE's options, sets PATH to
#            PATH_IN and AGENT_COMMAND_SHIMS_BIN to BIN (unset unless BIN_SET is 1), sources the file TIMES times,
#            and asserts that PATH is then PATH_WANT, that nothing was printed, that the shell exited 0, that no
#            variable name but PATH (and zsh's path, tied to it) appears in set's output that was not there before, and
#            that typeset -f prints the same functions. A PATH_IN of (unset) unsets PATH instead.
#          inner.sh, which each shell runs, takes its inputs from the environment, so no quoting differs between
#            shells, and uses only builtins, since PATH may hold nothing useful
set -eu
. "$(dirname "$0")/lib/harness.sh"
h_setup
E="$H_REPO/tree/share/agent-command-shims/env.sh"
D=/usr/local/mavergreen/agent-command-shims/bin
NL='
'
h_assert_ok test -f "$E"
h_assert_eq "# platform: host-agnostic -- sourced, not run, by sh, bash 3.2 and zsh 5.0.2 on Mac OS X 10.9 and later" "$(sed -n 1p "$E" 2>/dev/null)" "env.sh declares its platform"

cat > "$H/inner.sh" <<'EOF'
eval "$T_PRE"
if [ "$T_PATH" = "(unset)" ]; then unset PATH; else PATH=$T_PATH; fi
if [ "$T_BIN_SET" = 1 ]; then AGENT_COMMAND_SHIMS_BIN=$T_BIN; else unset AGENT_COMMAND_SHIMS_BIN; fi
i=0
set > "$T_OUT/b.vars"
typeset -f > "$T_OUT/b.fns"
while [ "$i" -lt "$T_TIMES" ]; do
  . "$T_E"
  i=$((i+1))
done
set > "$T_OUT/a.vars"
typeset -f > "$T_OUT/a.fns"
printf '%s' "$PATH" > "$T_OUT/path"
: > "$T_OUT/reached"
EOF

names() { sed -n 's/^\([A-Za-z_][A-Za-z0-9_]*\)=.*/\1/p' "$1" | grep -v -x -e PATH -e path | LC_ALL=C sort -u; }
sourced() {
  _sh=$1 _mode=$2 _label=$3 _bs=$4 _b=$5 _n=$6 _in=$7 _want=$8
  case "$_mode" in
    bare) _pre=: ;;
    set-eu) _pre='set -eu' ;;
    emulate-sh) _pre='emulate sh' ;;
    all) _pre='setopt KSH_ARRAYS NO_UNSET ERR_EXIT GLOB_SUBST SH_WORD_SPLIT' ;;
    *) _pre="setopt $_mode" ;;
  esac
  _tag="[$_sh $_mode] $_label"
  rm -rf "$H/o"; mkdir "$H/o"
  _rc=0
  /usr/bin/env -i HOME="$H/home" T_PRE="$_pre" T_PATH="$_in" T_BIN_SET="$_bs" T_BIN="$_b" T_TIMES="$_n" T_OUT="$H/o" \
    T_E="$E" /usr/bin/perl -e 'alarm 20; exec @ARGV' "$_sh" "$H/inner.sh" > "$H/o/stdout" 2> "$H/o/stderr" || _rc=$?
  h_assert_eq "0" "$_rc" "$_tag: exits 0"
  h_assert_ok test -f "$H/o/reached"
  h_assert_eq "" "$(cat "$H/o/stdout" "$H/o/stderr")" "$_tag: prints nothing"
  h_assert_eq "$_want" "$(cat "$H/o/path" 2>/dev/null || echo '(no PATH written)')" "$_tag: PATH"
  names "$H/o/b.vars" > "$H/o/b.names" 2>/dev/null || :
  names "$H/o/a.vars" > "$H/o/a.names" 2>/dev/null || :
  h_assert_eq "" "$(LC_ALL=C comm -13 "$H/o/b.names" "$H/o/a.names" 2>&1)" "$_tag: leaves no new variable names"
  h_assert_eq "" "$(cmp "$H/o/b.fns" "$H/o/a.fns" 2>&1)" "$_tag: leaves the functions as they were"
}

X="$H/my shims/bin"
SIMILAR="${D}2:/usr/bin:$D/:/opt$D:$D.old"
cases() {
  _s=$1 _m=$2
  sourced "$_s" "$_m" "default, absent from PATH" 0 "" 1 "/usr/bin:/bin" "$D:/usr/bin:/bin"
  sourced "$_s" "$_m" "default, first in PATH" 0 "" 1 "$D:/usr/bin:/bin" "$D:/usr/bin:/bin"
  sourced "$_s" "$_m" "default, in the middle of PATH" 0 "" 1 "/usr/bin:$D:/bin" "$D:/usr/bin:/bin"
  sourced "$_s" "$_m" "default, last in PATH" 0 "" 1 "/usr/bin:/bin:$D" "$D:/usr/bin:/bin"
  sourced "$_s" "$_m" "default, repeated in PATH" 0 "" 1 "$D:/usr/bin:$D:$D:/bin:$D" "$D:/usr/bin:/bin"
  sourced "$_s" "$_m" "default, PATH holds only it" 0 "" 1 "$D" "$D"
  sourced "$_s" "$_m" "an empty AGENT_COMMAND_SHIMS_BIN is the default" 1 "" 1 "/usr/bin:$D" "$D:/usr/bin"
  sourced "$_s" "$_m" "an empty PATH" 0 "" 1 "" "$D"
  sourced "$_s" "$_m" "PATH unset" 0 "" 1 "(unset)" "$D"
  sourced "$_s" "$_m" "PATH unset, explicit" 1 "$X" 1 "(unset)" "$X"
  sourced "$_s" "$_m" "empty entries are kept" 0 "" 1 "/usr/bin::$D::/bin:" "$D:/usr/bin:::/bin:"
  sourced "$_s" "$_m" "a leading empty entry is kept" 0 "" 1 ":/usr/bin" "$D::/usr/bin"
  sourced "$_s" "$_m" "entries that only look like it stay" 0 "" 1 "$SIMILAR" "$D:$SIMILAR"
  sourced "$_s" "$_m" "an explicit directory with a space" 1 "$X" 1 "/usr/bin:$X:/bin:$X" "$X:/usr/bin:/bin"
  sourced "$_s" "$_m" "an explicit directory leaves the default where it is" 1 "$X" 1 "$D:/usr/bin" "$X:$D:/usr/bin"
  sourced "$_s" "$_m" "an explicit directory with pattern characters is taken literally" 1 "/opt/a*b[c]" 1 "/opt/aZb[c]:/opt/a*b[c]:/opt/abc" "/opt/a*b[c]:/opt/aZb[c]:/opt/abc"
  sourced "$_s" "$_m" "sourced 5 times" 0 "" 5 "/usr/bin:$D:/bin:$D" "$D:/usr/bin:/bin"
  sourced "$_s" "$_m" "sourced 5 times, explicit" 1 "$X" 5 "$X:/usr/bin:$X" "$X:/usr/bin"
}

mkdir -p "$H/home"
for s in /bin/sh /bin/bash; do
  for m in bare set-eu; do cases "$s" "$m"; done
done
for s in /bin/zsh /opt/pkg/bin/zsh; do
  [ -x "$s" ] || continue
  for m in bare KSH_ARRAYS NO_UNSET ERR_EXIT GLOB_SUBST SH_WORD_SPLIT all emulate-sh; do cases "$s" "$m"; done
done

# platform: on 10.9 /etc/zshenv runs path_helper, which moves an inherited PATH's entries behind /usr/bin
T="$H_REPO/tree/bin"
rc=0
out="$(/usr/bin/env -i HOME="$H/home" PATH="$T:/usr/bin:/bin" AGENT_COMMAND_SHIMS_BIN="$T" E="$E" \
  /usr/bin/perl -e 'alarm 20; exec @ARGV' /bin/zsh -c 'command -v sed; . "$E"; command -v sed' 2>&1)" || rc=$?
h_assert_eq "0|/usr/bin/sed$NL$T/sed" "$rc|$out" "[/bin/zsh -c, after path_helper] sed is /usr/bin's until env.sh puts the shims first"

h_done
