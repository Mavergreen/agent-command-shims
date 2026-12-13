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

Once Claude Code, Codex, Pi, Antigravity CLI or Prospero uses the shims, it puts that directory (or the copy
bundled in its own standalone archive) first on the PATH of the shell it gives its agent. You do not set
anything up.

## On your own PATH

To use the shims yourself, put the directory first on your PATH:

    PATH=/usr/local/mavergreen/shims/bin:$PATH

These calls are read the GNU way, where 10.9's own tools read them differently:

- `sed -i SUFFIX`: when the argument after `-i` is not empty and does not start with `.` or `~`, it is GNU's
  next argument, and no backup is made. `sed -i -e s/a/A/ file` edits `file` and leaves nothing
  else. On 10.9's `sed`, `-e` is the backup suffix, so the same call also leaves `file-e` behind.
  A suffix such as `.bak` or `~` is still 10.9's.
- `base64 -d`: it decodes, as GNU's does. On 10.9's `base64`, `-d` means debug, and `base64 -d file`
  re-encodes. Decode with `-D` on 10.9's own tool.

## What they hold in memory

The shims' own code stays under 64 MB on endless or huge input, except these. A call the shim hands to 10.9's
own tool behaves as that tool does.

- `sort` and `tac` hold their whole input. `tac` takes about the input's size plus 6 MB. `sort -V` and `sort -h`
  take the input's size plus about 50 to 64 bytes a line: about twice the input on lines of 100 bytes, and
  six or seven times it on lines of 10 bytes, such as version strings.
- `head -n -N` and `head -c -N` (all but the last N) hold the last N lines or bytes before printing them.
- One endless line with no newline grows without limit in these calls:
  - `head` with no count (10.9's `head`). Give it a count, such as `head -n 10`, and the shim streams it;
  - plain `sort` (10.9's `sort`; 379 MB);
  - `head -n -N`, as GNU's does;
  - `uniq -w`, `uniq -D` and `uniq` with a long option, which hold one line at a time. Plain `uniq` is 10.9's
    and stays small.
