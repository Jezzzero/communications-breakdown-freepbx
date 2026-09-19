#!/usr/bin/env bash
# Checkpoint helpers for Bluehost deploy recovery (local side).
# Usage:
#   bh-checkpoint.sh save <name> <file...>
#   bh-checkpoint.sh verify <name> <file...>   # compare local hashes to saved
#   bh-checkpoint.sh list

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

bh_mkdirs

cmd="${1:-list}"
shift || true

case "${cmd}" in
  save)
    name="${1:?name required}"; shift
    dest="${BH_CHECKPOINT_DIR}/${name}"
    mkdir -p "${dest}/files"
    : >"${dest}/hashes.sha256"
    for f in "$@"; do
      base="$(basename "${f}")"
      cp -a "${f}" "${dest}/files/${base}"
      printf '%s  %s\n' "$(bh_sha256_file "${f}")" "${base}" >>"${dest}/hashes.sha256"
    done
    printf 'saved_utc=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >"${dest}/meta.txt"
    bh_log INFO "Checkpoint saved name=${name}"
    ;;
  verify)
    name="${1:?name required}"; shift
    dest="${BH_CHECKPOINT_DIR}/${name}"
    [[ -f "${dest}/hashes.sha256" ]] || { bh_log ERROR "No checkpoint ${name}"; exit 1; }
    ok=0
    while read -r hash file; do
      [[ -z "${hash}" ]] && continue
      for f in "$@"; do
        if [[ "$(basename "${f}")" == "${file}" ]]; then
          cur="$(bh_sha256_file "${f}")"
          if [[ "${cur}" == "${hash}" ]]; then
            bh_log INFO "HASH_MATCH ${file}"
            ok=1
          else
            bh_log INFO "HASH_DIFF ${file} checkpoint=${hash} current=${cur}"
          fi
        fi
      done
    done <"${dest}/hashes.sha256"
    exit 0
    ;;
  list)
    ls -1 "${BH_CHECKPOINT_DIR}" 2>/dev/null || true
    ;;
  *)
    echo "Usage: $0 {save|verify|list} ..." >&2
    exit 2
    ;;
esac
