# Agent Command Shims for Mavericks

Coding agents are often surprised by the behavior (or nonexistence) of some common Unix shell commands on Mac OS X 10.9 Mavericks.
These commands make most of the surprises go away.

## How to use

For your Mavergreen-packaged coding agents, no setup required.

If you also want these commands to be found and used preferentially in your own shell sessions, their directory has to come first in your `PATH`, ahead of `/usr/bin`.

That's trickier than it sounds.
On Mac OS X, every zsh runs `/etc/zshenv`, whose `path_helper` moves any `PATH` entries it inherited behind the system's own.
So a plain `PATH=...:$PATH` set in a parent shell, or anywhere that runs before `/etc/zshenv`, ends up behind `/usr/bin` and loses.

What works: in a file that runs after `path_helper` (for zsh, `~/.zshenv`; for bash, `~/.bash_profile`), take the directory out of `PATH` wherever it is, then put it back at the front:

```sh
_acs_d=/usr/local/mavergreen/agent-command-shims/bin
_acs_p=":$PATH:"
while :; do
  case "$_acs_p" in
    *":$_acs_d:"*) _acs_p="${_acs_p%%:"$_acs_d":*}:${_acs_p#*:"$_acs_d":}" ;;
    *) break ;;
  esac
done
_acs_p="${_acs_p#:}"; _acs_p="${_acs_p%:}"
PATH="$_acs_d${_acs_p:+:$_acs_p}"
export PATH
unset _acs_d _acs_p
```

It works the same in zsh, bash and sh.

## For agent products

A coding agent that wants these commands first in its shell sources one file, once or many times, from whatever shell it starts:

```sh
AGENT_COMMAND_SHIMS_BIN=/usr/local/mavergreen/agent-command-shims/bin  # or wherever the shims are
export AGENT_COMMAND_SHIMS_BIN
. "$AGENT_COMMAND_SHIMS_BIN/../share/agent-command-shims/env.sh"
```

The file sits beside `bin`, so its path follows the variable: `share/agent-command-shims/env.sh` next to the `bin` that `AGENT_COMMAND_SHIMS_BIN` names.

`env.sh` does the same as the recipe above: it takes `$AGENT_COMMAND_SHIMS_BIN`, or the installed `bin` when that is unset or empty, out of `PATH` wherever it is, then puts it first.
It changes nothing but `PATH`, prints nothing, and works in sh, bash and zsh, whatever options the person's zsh has set.
A product that bundles the standalone archive sets the variable, and so reaches the file, through the product's `current` link to the archive, so an update never pulls it out from under a running shell.

## What's included

- Wrappers to add GNU options for `base64`, `cat`, `date`, `env`, `head`, `mktemp`, `paste`, `readlink`, `sed`, `sort`, `uniq`, `xargs`
- Implementations of `realpath`, `setsid`, `tac`, `timeout`

## Compatibility

| Invocation | 10.9 behavior | Agent expectation | Wrapper behavior |
|---|---|---|---|
| `sed -i -e s/a/A/ file` | edits `file`, keeping a `file-e` backup | `sed -i -e` creates no stray files | makes no backup |
| `base64 -d` | turns on debugging (`-D` is the decode option) | `-d` decodes | decodes |
| `cat -v`, `-e`, `-t` | passes non-ASCII bytes through | `-v` makes hidden bytes visible | shows non-ASCII with `M-` notation |
