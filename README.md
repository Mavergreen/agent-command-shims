# Shims for Mavericks

This README has not been read or edited by a human.

Shims make 16 commands that coding agents expect work on Mac OS X 10.9 Mavericks: base64, cat, date, env,
head, mktemp, paste, readlink, realpath, sed, setsid, sort, tac, timeout, uniq and xargs. Each is a `/bin/sh`
or `/usr/bin/perl` script (perl 5.16, the perl 10.9 ships), and needs nothing else. Four are GNU commands that
10.9 lacks (realpath, setsid, tac, timeout). The other twelve accept GNU calls that 10.9's own tool
refuses, such as `sed -r`, `head -n -3`, `readlink -f`, `date -d @SECONDS` and `sort -V`. A call that 10.9's
own tool already accepts goes to that tool, and `tests/unchanged-test.sh` checks that its output and exit
status are unchanged.

## Who uses them

The shims are for coding agents only. They are not on your PATH, and the package links nothing into
`/usr/local/mavergreen/bin`. It installs them in `/usr/local/mavergreen/shims/bin`.

Claude Code, Codex, Pi, Antigravity CLI and Prospero each put that directory (or the copy bundled in their
own standalone archive) first on the PATH of the shell they give their agent. You do not set anything up.

## On your own PATH

To use the shims yourself, put the directory first on your PATH:

    PATH=/usr/local/mavergreen/shims/bin:$PATH

Two calls then behave differently from 10.9's own tools. They are the only calls the shims change that 10.9
accepts.

- `sed -i SUFFIX`: when the argument after `-i` is not empty and does not start with `.` or `~`, it is GNU's
  next argument, and no backup is made. `sed -i -e s/a/A/ file` edits `file` with the script `s/a/A/`. On
  10.9's `sed`, `-e` is the backup suffix, so the script is `s/a/A/`'s file operand and `file-e` is left behind.
  A suffix such as `.bak` or `~` is still 10.9's.
- `base64 -d`: it decodes, as GNU's does. On 10.9's `base64`, `-d` means debug, and `base64 -d file`
  re-encodes. Decode with `-D` on 10.9's own tool.

## What they hold in memory

On endless or huge input the shims stay under 64 MB, except these.

- `sort` and `tac` hold their whole input. `tac` takes about the input's size plus 6 MB. `sort -V` and `sort -h`
  take about twice the input's size on lines of 100 bytes.
- `head -n -N` and `head -c -N` (all but the last N) hold the last N lines or bytes before printing them.
