#!/usr/bin/env bash
# Runs sonyeq for the widget:  scripts/sony.sh <sonyeq arguments...>
#
# - Finds sonyeq: $SONYEQ_BIN (the "sonyeq path" setting), then PATH, then the usual
#   per-user install folders (the shell may start with a shorter PATH than your terminal).
# - Stops after 25 seconds, so a stuck Bluetooth call cannot pile up behind the refresh timer.
# - sonyeq not found: prints {"error": ..., "missing": true} and exits 127, which the widget
#   shows as "sonyeq is not installed".
#
# The arguments are passed through untouched; the widget only builds them from fixed lists.
set -u

bin=${SONYEQ_BIN:-}

if [[ -z $bin ]]; then
  bin=$(command -v sonyeq 2>/dev/null || true)
fi
if [[ -z $bin ]]; then
  for candidate in "$HOME/.local/bin/sonyeq" "$HOME/.local/share/pipx/venvs/sonyeq/bin/sonyeq" "$HOME/.local/pipx/venvs/sonyeq/bin/sonyeq"; do
    if [[ -x $candidate ]]; then bin=$candidate; break; fi
  done
fi

if [[ -z $bin || ! -x $bin ]]; then
  printf '%s\n' '{"error": "sonyeq is not installed", "missing": true}'
  exit 127
fi

exec timeout "${SONY_TIMEOUT:-25}" "$bin" "$@"
