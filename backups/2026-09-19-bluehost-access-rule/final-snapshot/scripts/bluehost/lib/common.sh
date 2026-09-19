#!/usr/bin/env bash
# Shared helpers for Bluehost access wrappers.
# No credentials. No fixed cooldowns.

set -euo pipefail

BH_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BH_ROOT_DIR="$(cd "${BH_LIB_DIR}/.." && pwd)"

# Runtime dirs (override for tests)
: "${BH_STATE_DIR:=${XDG_RUNTIME_DIR:-/tmp}/comm-breakdown-bluehost}"
: "${BH_LOCK_DIR:=${BH_STATE_DIR}/locks}"
: "${BH_CM_DIR:=${BH_STATE_DIR}/cm}"
: "${BH_LOG_DIR:=${BH_STATE_DIR}/logs}"
: "${BH_CHECKPOINT_DIR:=${BH_STATE_DIR}/checkpoints}"

# Default SSH target alias for Bluehost shared hosting
: "${BH_SSH_TARGET:=website}"

bh_mkdirs() {
  mkdir -p "${BH_LOCK_DIR}" "${BH_CM_DIR}" "${BH_LOG_DIR}" "${BH_CHECKPOINT_DIR}"
}

bh_host_key() {
  local target="${1:-${BH_SSH_TARGET}}"
  # Stable filesystem-safe key
  printf '%s' "${target}" | tr -c 'A-Za-z0-9._-' '_'
}

# Known Bluehost shared-host identifiers (hostname/IP/alias).
# Regex is local to the function so exported -f children still enforce it.
bh_is_bluehost_target() {
  local target="${1:-}"
  local re='^(website|box5192\.bluehost\.com|162\.241\.230\.71|comm-breakdown\.com|www\.comm-breakdown\.com|stories\.comm-breakdown\.com|admin\.comm-breakdown\.com|portal\.comm-breakdown\.com|phone\.comm-breakdown\.com)$'
  [[ "${target}" =~ ${re} ]]
}

bh_lock_path() {
  local key
  key="$(bh_host_key "${1:-${BH_SSH_TARGET}}")"
  printf '%s/%s.lock' "${BH_LOCK_DIR}" "${key}"
}

bh_control_path() {
  local key
  key="$(bh_host_key "${1:-${BH_SSH_TARGET}}")"
  printf '%s/%s.sock' "${BH_CM_DIR}" "${key}"
}

bh_log() {
  local level="$1"; shift
  local ts
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  printf '%s [%s] %s\n' "${ts}" "${level}" "$*" | tee -a "${BH_LOG_DIR}/bluehost-access.log" >&2
}

bh_record_error() {
  local msg="$1"
  local ts
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  printf '%s %s\n' "${ts}" "${msg}" >> "${BH_LOG_DIR}/transport-errors.log"
  bh_log ERROR "${msg}"
}

# Transport failures that trigger immediate recovery (no cooldown).
bh_is_transport_failure() {
  local text="${1:-}"
  grep -qiE 'connection (closed|reset|refused|timed out)|broken pipe|stale|mux_client|Control socket|No such file|Connection timed out|Network is unreachable|kex_exchange_identification|banner exchange' <<<"${text}"
}

# Detect other ssh processes targeting known Bluehost hosts (best-effort).
# Returns 0 if a conflicting process exists.
bh_conflicting_ssh_exists() {
  local self_pid=$$
  local pat='box5192\.bluehost\.com|162\.241\.230\.71|comm-breakdown\.com'
  # shellcheck disable=SC2009
  if ps -eo pid=,args= 2>/dev/null | grep -E "ssh(\s|$)" | grep -E "${pat}|[[:space:]]website(\s|$)" | grep -v grep | grep -v " ${self_pid} " >/tmp/bh-ssh-ps.$$ 2>/dev/null; then
    if [[ -s /tmp/bh-ssh-ps.$$ ]]; then
      cat /tmp/bh-ssh-ps.$$ >&2 || true
      rm -f /tmp/bh-ssh-ps.$$
      return 0
    fi
  fi
  rm -f /tmp/bh-ssh-ps.$$
  return 1
}

bh_control_socket_live() {
  local sock
  sock="$(bh_control_path "${1:-${BH_SSH_TARGET}}")"
  [[ -S "${sock}" ]] || return 1
  # ssh -O check exits 0 when mux is alive
  ssh -o ControlPath="${sock}" -O check "${1:-${BH_SSH_TARGET}}" >/dev/null 2>&1
}

bh_ssh_base_opts() {
  local sock
  sock="$(bh_control_path "${1:-${BH_SSH_TARGET}}")"
  # ControlMaster=auto: reuse if present, else create when establishing.
  printf -- '-o ControlMaster=auto -o ControlPersist=300 -o ControlPath=%s -o BatchMode=yes -o StrictHostKeyChecking=accept-new' "${sock}"
}

# Acquire exclusive host lock. Prints lock FD via BH_LOCK_FD env when sourced carefully;
# wrappers use flock -x with exec.
bh_assert_single_session_policy() {
  if bh_conflicting_ssh_exists; then
    bh_log ERROR "Conflicting Bluehost SSH process detected; refusing second user-controlled session"
    return 1
  fi
  return 0
}

# Cron minute-field validator: reject schedules that fire more often than every 15 minutes.
# Accepts crontab minute fields: N, */N, N-M/N, lists of those, or fixed minutes with spacing >=15.
bh_cron_minute_ok() {
  local minute="$1"
  local token min_interval=15

  if [[ "${minute}" == "*" ]]; then
    return 1
  fi

  IFS=',' read -r -a tokens <<<"${minute}"
  local -a fixed=()
  for token in "${tokens[@]}"; do
    token="${token// /}"
    if [[ "${token}" =~ ^\*/([0-9]+)$ ]]; then
      if (( ${BASH_REMATCH[1]} < min_interval )); then
        return 1
      fi
      continue
    fi
    if [[ "${token}" =~ ^([0-9]+)-([0-9]+)/([0-9]+)$ ]]; then
      if (( ${BASH_REMATCH[3]} < min_interval )); then
        return 1
      fi
      continue
    fi
    if [[ "${token}" =~ ^([0-9]+)$ ]]; then
      fixed+=("${BASH_REMATCH[1]}")
      continue
    fi
    if [[ "${token}" =~ ^([0-9]+)-([0-9]+)$ ]]; then
      # Contiguous ranges imply every minute in range — reject.
      return 1
    fi
    # Unknown form: fail closed
    return 1
  done

  if ((${#fixed[@]} > 1)); then
    local sorted
    mapfile -t sorted < <(printf '%s\n' "${fixed[@]}" | sort -n)
    local i diff
    for ((i = 1; i < ${#sorted[@]}; i++)); do
      diff=$(( sorted[i] - sorted[i-1] ))
      if (( diff < min_interval )); then
        return 1
      fi
    done
    # Also wrap midnight: last → first+60
    diff=$(( sorted[0] + 60 - sorted[${#sorted[@]}-1] ))
    if (( diff < min_interval )); then
      return 1
    fi
  fi
  return 0
}

bh_sha256_file() {
  local f="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "${f}" | awk '{print $1}'
  else
    shasum -a 256 "${f}" | awk '{print $1}'
  fi
}

export BH_STATE_DIR BH_LOCK_DIR BH_CM_DIR BH_LOG_DIR BH_CHECKPOINT_DIR BH_SSH_TARGET
export -f bh_mkdirs bh_host_key bh_is_bluehost_target bh_lock_path bh_control_path bh_log bh_record_error
export -f bh_is_transport_failure bh_conflicting_ssh_exists bh_control_socket_live bh_ssh_base_opts
export -f bh_assert_single_session_policy bh_cron_minute_ok bh_sha256_file
