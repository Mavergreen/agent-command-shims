#!/bin/sh
# platform: host-agnostic -- shipyard's build_updater.sh builds with clang22 on Linux, a modern Mac and 10.9
#   usage: build-updater.sh VERSION OUT-DIR
#          Builds OUT-DIR/agent-command-shims-updater.app, x86_64 at 10.9, through shipyard's build_updater.sh with the
#          clang22 release components/clang22 pins and the family key in updater/ed25519_key.pub, and
#          prints its path. The build logs go to stderr.
set -eu
[ $# -eq 2 ] || { echo "usage: build-updater.sh VERSION OUT-DIR" >&2; exit 2; }
REPO=$(cd "$(dirname "$0")/.." && pwd)
. "$REPO/build/msc.sh"
exec sh "$SHIPYARD_SCRIPTS/build_updater.sh" --product agent-command-shims --display-name "Mavericks Agent Command Shims" \
  --confirm-title "Agent Command Shims for Mavericks updated" \
  --confirm-body "The shims were updated. Agents started from now on run the new version." \
  --pubkey "$REPO/updater/ed25519_key.pub" --version "$1" --clang22-pin "$REPO/components/clang22" \
  --arch x86_64 --generic-icon --out-dir "$2"
