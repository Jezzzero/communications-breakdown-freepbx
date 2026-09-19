#!/usr/bin/env bash
# Immediate Bluehost ControlMaster / control-socket recovery.
# NO fixed cooldown. NO rapid multi-retry loops. Single clean reset path.
#
# Usage: bh-recover.sh [target] ["error message"]

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

bh_mkdirs

target="${1:-${BH_SSH_TARGET}}"
err_msg="${2:-transport failure}"
sock="$(bh_control_path "${target}")"
lock="$(bh_lock_path "${target}")"

bh_record_error "recover_start target=${target} err=${err_msg}"

# 3–5: stale ControlMaster / socket only
stale=0
if [[ -S "${sock}" ]] || [[ -e "${sock}" ]]; then
  if ! ssh -o ControlPath="${sock}" -O check "${target}" >/dev/null 2>&1; then
    stale=1
  fi
fi

if (( stale == 1 )) || [[ -e "${sock}" && ! -S "${sock}" ]]; then
  # Terminate only mux masters bound to this control path (best-effort).
  # shellcheck disable=SC2009
  while read -r pid; do
    [[ -n "${pid}" ]] || continue
    if [[ -r "/proc/${pid}/cmdline" ]] && tr '\0' ' ' <"/proc/${pid}/cmdline" | grep -q "ControlPath=${sock}\|${sock}"; then
      bh_log INFO "Terminating stale ControlMaster pid=${pid}"
      kill "${pid}" 2>/dev/null || true
    fi
  done < <(ps -eo pid= 2>/dev/null || true)

  # Also try ssh -O exit in case master still responds partially
  ssh -o ControlPath="${sock}" -O exit "${target}" >/dev/null 2>&1 || true

  if [[ -e "${sock}" ]]; then
    bh_log INFO "Removing stale control socket ${sock}"
    rm -f "${sock}"
  fi
else
  bh_log INFO "Control socket not stale or absent; skipping kill/rm"
fi

# 6: release + reacquire handled by caller via flock around recover+retry once.
# Clear holder marker if we own recovery under the lock.
rm -f "${lock}.holder"

# 7: confirm no other active Bluehost connection
if bh_conflicting_ssh_exists; then
  bh_log ERROR "Another Bluehost SSH process is active; aborting reconnect"
  exit 1
fi

bh_log INFO "Recovery complete for target=${target} (no cooldown applied)"
exit 0
