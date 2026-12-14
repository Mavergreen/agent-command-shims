# Build ingredients

Everything baked into what Agent Command Shims for Mavericks ships, and how a change to it reaches a release.

This product is **its own upstream**: nothing external releases it.

| Ingredient | Pinned in | Renovate | On a bump |
|---|---|---|---|
| clang22 (compiles and links the Sparkle updater, x86_64 at 10.9) | `components/clang22/version` | ✅ `github-releases` on `Mavergreen/clang-22`, `-mavericks.N` versioning | a bump repackages |
| packaging and signing scripts, the updater's sources and Sparkle | `Mavergreen/shipyard@v1` | ✅ github-actions manager tracks the tag | `@v1` moves without the pin changing, so nothing repackages by itself |

## Versioning

- self-upstream-date

## Declared state

- upstream: UPSTREAM_VERSION
- clang22: components/clang22/version

## Trust

- trust: none: sh and stock /usr/bin/perl scripts; no TLS, no network

## Conformance deviations

- standalone-text:share/agent-command-shims/env.sh: the shared env file's contract (claude-code's adoption design, Addendum) makes the pkg's bin, /usr/local/mavergreen/agent-command-shims/bin, its fallback when AGENT_COMMAND_SHIMS_BIN is unset or empty; every standalone caller sets the variable, so an archive never reads that path. Reconsider if the contract drops the fallback.

## Upstream release notes

No upstream release notes: this repo is its own upstream.
