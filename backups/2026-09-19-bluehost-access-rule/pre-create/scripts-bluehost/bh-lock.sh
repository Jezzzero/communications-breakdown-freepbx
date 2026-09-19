#!/usr/bin/env bash
# Acquire/release host-specific Bluehost access lock (flock).
# Usage:
#   bh-lock.sh acquire [target]
#   bh-lock.sh release [target]   # closes FD held by this process tree via lock file marker
#   bh-lock.sh status [target]
#
# Wrappers normally use: flock -x "$(bh_lock_path)" -c '...'
# This helper exists for status checks and explicit coordinator ownership.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

bh_mkdirs

cmd="${1:-status}"
target="${2:-${BH_SSH_TARGET}}"
lock="$(bh_lock_path "${target}")"
holder="${lock}.holder"

case "${cmd}" in
  acquire)
    exec 9>"${lock}"
    if ! flock -n 9; then
      bh_log ERROR "Bluehost lock busy for target=${target} path=${lock}"
      if [[ -f "${holder}" ]]; then
        bh_log ERROR "holder=$(cat "${holder}" 2>/dev/null || true)"
      fi
      exit 1
    fi
    printf 'pid=%s ts=%s target=%s\n' "$$" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${target}" >"${holder}"
    bh_log INFO "Acquired Bluehost lock target=${target}"
    # Keep lock for lifetime of this process if sourced via wrapper; for CLI, hold until release signal.
    if [[ -n "${BH_LOCK_HOLD:-}" ]]; then
      # Stay alive holding the lock until SIGTERM/SIGINT (no fixed cooldown; idle wait only).
      trap 'rm -f "${holder}"; bh_log INFO "Released Bluehost lock target=${target}"; exit 0' INT TERM EXIT
      while true; do
        sleep 60 &
        wait $! || true
      done
    fi
    ;;
  release)
    if [[ -f "${holder}" ]]; then
      rm -f "${holder}"
    fi
    bh_log INFO "Release requested for target=${target} (flock drops when holder process exits)"
    ;;
  status)
    if [[ -f "${holder}" ]]; then
      echo "LOCKED $(cat "${holder}")"
      exit 0
    fi
    if flock -n "${lock}" true 2>/dev/null; then
      echo "UNLOCKED target=${target}"
      exit 0
    fi
    echo "LOCKED target=${target} (no holder file)"
    ;;
  *)
    echo "Usage: $0 {acquire|release|status} [target]" >&2
    exit 2
    ;;
esac
