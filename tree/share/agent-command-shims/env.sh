# platform: host-agnostic -- sourced, not run, by sh, bash 3.2 and zsh 5.0.2 on Mac OS X 10.9 and later
#   usage: AGENT_COMMAND_SHIMS_BIN=DIR; . /usr/local/mavergreen/agent-command-shims/share/agent-command-shims/env.sh
#          One source line puts the shims first on PATH, ahead of /usr/bin, for an agent's shell. It takes the
#          directory from AGENT_COMMAND_SHIMS_BIN, which the agent's launcher exports, or, when that is unset or
#          empty, /usr/local/mavergreen/agent-command-shims/bin; it never locates itself. It removes every copy of
#          the directory from PATH, then prepends it once, keeping every other entry, empty ones included, in
#          order. It changes PATH alone, prints nothing, leaves no variable or function behind, and may be sourced
#          any number of times. A standalone archive's caller sources it through current/, so that an update never
#          removes it from under a running shell.
# spec: claude-code .superpowers/specs/2026-12-14-adopt-agent-command-shims-design.md "Addendum" -- the contract
#       agy, pi and claude-code source this file by
# platform: zsh runs the body in an anonymous function under emulate -L zsh, so a person's own options (KSH_ARRAYS,
#           NO_UNSET, ERR_EXIT, GLOB_SUBST, SH_WORD_SPLIT, emulate sh) cannot change it, and its locals die with it.
#           It is in eval because sh and bash cannot parse an anonymous function.
if [ -n "${ZSH_VERSION-}" ]; then
  eval '() {
    emulate -L zsh
    local d="${AGENT_COMMAND_SHIMS_BIN:-/usr/local/mavergreen/agent-command-shims/bin}" p=":${PATH-}:"
    while [[ $p == *":$d:"* ]]; do
      p="${p%%:"$d":*}:${p#*:"$d":}"
    done
    p="${p#:}"
    p="${p%:}"
    PATH="$d${p:+:$p}"
    export PATH
  }'
else
  __acs_d="${AGENT_COMMAND_SHIMS_BIN:-/usr/local/mavergreen/agent-command-shims/bin}"
  __acs_p=":${PATH-}:"
  while :; do
    case "$__acs_p" in
      *":$__acs_d:"*) __acs_p="${__acs_p%%:"$__acs_d":*}:${__acs_p#*:"$__acs_d":}" ;;
      *) break ;;
    esac
  done
  __acs_p="${__acs_p#:}"
  __acs_p="${__acs_p%:}"
  PATH="$__acs_d${__acs_p:+:$__acs_p}"
  export PATH
  unset __acs_d __acs_p
fi
