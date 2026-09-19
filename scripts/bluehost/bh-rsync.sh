#!/usr/bin/env bash
# Bluehost rsync-over-SSH via shared ControlMaster + host lock (serialized).
# Usage: bh-rsync.sh [-t target] [rsync args...]
# Always injects -e "ssh <ControlMaster opts>".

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
      echo "Usage: $0 [-t target] [rsync args...]" >&2
      exit 0
      ;;
    *) break ;;
  esac
done

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 [-t target] [rsync args...]" >&2
  exit 2
fi

if ! bh_is_bluehost_target "${target}"; then
  bh_log ERROR "Refusing non-Bluehost or unknown target '${target}'."
  exit 2
fi

export BH_SSH_TARGET="${target}"
lock="$(bh_lock_path "${target}")"
err_file="$(mktemp)"
trap 'rm -f "${err_file}"' EXIT

ssh_e() {
  # shellcheck disable=SC2046
  printf 'ssh %s' "$(bh_ssh_base_opts "${BH_SSH_TARGET}")"
}

run_rsync() {
  rsync -e "$(ssh_e)" "$@"
}

(
  flock -x 9 || exit 1
  printf 'pid=%s ts=%s target=%s op=rsync\n' "$$" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${target}" >"${lock}.holder"
  if ! bh_assert_single_session_policy; then
    rm -f "${lock}.holder"
    exit 1
  fi

  set +e
  run_rsync "$@" 2>"${err_file}"
  rc=$?
  set -e
  err="$(cat "${err_file}" 2>/dev/null || true)"

  if (( rc == 0 )); then
    rm -f "${lock}.holder"
    exit 0
  fi

  if bh_is_transport_failure "${err}"; then
    bh_record_error "bh-rsync transport failure rc=${rc} err=${err}"
    "${SCRIPT_DIR}/bh-recover.sh" "${target}" "${err}"
    if ! bh_assert_single_session_policy; then
      rm -f "${lock}.holder"
      exit 1
    fi
    : >"${err_file}"
    set +e
    run_rsync "$@" 2>"${err_file}"
    rc=$?
    set -e
    err="$(cat "${err_file}" 2>/dev/null || true)"
    if (( rc != 0 )); then
      bh_record_error "bh-rsync post-recover failure rc=${rc} err=${err}"
      [[ -n "${err}" ]] && printf '%s\n' "${err}" >&2
    fi
    rm -f "${lock}.holder"
    exit "${rc}"
  fi

  [[ -n "${err}" ]] && printf '%s\n' "${err}" >&2
  rm -f "${lock}.holder"
  exit "${rc}"
) 9>"${lock}"
