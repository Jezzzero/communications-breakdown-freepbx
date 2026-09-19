#!/usr/bin/env bash
# Single multiplexed Bluehost SSH entry point.
# Serializes via host lock; one ControlMaster; one transport-failure recover+retry (no cooldown).
#
# Usage:
#   bh-ssh.sh [-t target] [--] remote-command...
#   BH_SSH_TARGET=website bh-ssh.sh 'hostname; whoami'

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

bh_mkdirs

target="${BH_SSH_TARGET}"
while [[ $# -gt 0 ]]; do
  case "$1" in
    -t|--target) target="$2"; shift 2 ;;
    --) shift; break ;;
    -h|--help)
      echo "Usage: $0 [-t target] [--] remote-command..." >&2
      exit 0
      ;;
    *) break ;;
  esac
done

if [[ $# -eq 0 ]]; then
  echo "Usage: $0 [-t target] [--] remote-command..." >&2
  exit 2
fi

if ! bh_is_bluehost_target "${target}"; then
  bh_log ERROR "Refusing non-Bluehost or unknown target '${target}'."
  exit 2
fi

export BH_SSH_TARGET="${target}"
lock="$(bh_lock_path "${target}")"
remote_cmd="$*"
err_file="$(mktemp)"
out_file="$(mktemp)"
trap 'rm -f "${err_file}" "${out_file}"' EXIT

bh_ssh_execute() {
  # shellcheck disable=SC2046
  ssh $(bh_ssh_base_opts "${BH_SSH_TARGET}") "${BH_SSH_TARGET}" "${remote_cmd}"
}

(
  flock -x 9 || exit 1
  printf 'pid=%s ts=%s target=%s\n' "$$" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${target}" >"${lock}.holder"

  if ! bh_assert_single_session_policy; then
    rm -f "${lock}.holder"
    exit 1
  fi

  set +e
  bh_ssh_execute >"${out_file}" 2>"${err_file}"
  rc=$?
  set -e
  err="$(cat "${err_file}" 2>/dev/null || true)"

  if (( rc == 0 )); then
    cat "${out_file}"
    rm -f "${lock}.holder"
    exit 0
  fi

  if bh_is_transport_failure "${err}"; then
    bh_record_error "bh-ssh transport failure rc=${rc} target=${target} err=${err}"
    "${SCRIPT_DIR}/bh-recover.sh" "${target}" "${err}"
    if ! bh_assert_single_session_policy; then
      rm -f "${lock}.holder"
      exit 1
    fi
    # Exactly one post-recover attempt — no cooldown, no loop.
    : >"${err_file}"
    : >"${out_file}"
    set +e
    bh_ssh_execute >"${out_file}" 2>"${err_file}"
    rc=$?
    set -e
    err="$(cat "${err_file}" 2>/dev/null || true)"
    if (( rc == 0 )); then
      cat "${out_file}"
      rm -f "${lock}.holder"
      exit 0
    fi
    bh_record_error "bh-ssh post-recover failure rc=${rc} target=${target} err=${err}"
    if bh_is_transport_failure "${err}"; then
      bh_log ERROR "Provider-side or auth refusal after clean reset; preserving local work. Do not open more SSH sessions."
    fi
    [[ -n "${err}" ]] && printf '%s\n' "${err}" >&2
    rm -f "${lock}.holder"
    exit "${rc}"
  fi

  [[ -n "${err}" ]] && printf '%s\n' "${err}" >&2
  [[ -s "${out_file}" ]] && cat "${out_file}"
  rm -f "${lock}.holder"
  exit "${rc}"
) 9>"${lock}"
