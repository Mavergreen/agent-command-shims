# Agent Command Shims for Mavericks

Coding agents are often surprised by the behavior (or nonexistence) of some common Unix shell commands on Mac OS X 10.9 Mavericks.
These commands make most of the surprises go away.

## How to use

For your Mavergreen-packaged coding agents, no setup required.

If you also want these commands to be found and used preferentially in your own shell sessions:

```sh
PATH=/usr/local/mavergreen/agent-command-shims/bin:$PATH
```

## What's included

- Wrappers to add GNU options for `base64`, `cat`, `date`, `env`, `head`, `mktemp`, `paste`, `readlink`, `sed`, `sort`, `uniq`, `xargs`
- Implementations of `realpath`, `setsid`, `tac`, `timeout`

## Compatibility

| Invocation | 10.9 behavior | Agent expectation | Wrapper behavior |
|---|---|---|---|
| `sed -i -e s/a/A/ file` | edits `file`, keeping a `file-e` backup | `sed -i -e` creates no stray files | makes no backup |
| `base64 -d` | turns on debugging (`-D` is the decode option) | `-d` decodes | decodes |
| `cat -v`, `-e`, `-t` | passes non-ASCII bytes through | `-v` makes hidden bytes visible | shows non-ASCII with `M-` notation |
| `date -r -86400` | prints pre-1970 date | `-r` takes a filename | fails |
