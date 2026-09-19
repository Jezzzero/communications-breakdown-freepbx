#!/usr/bin/env bash
# Validate Bluehost cron schedules: reject intervals shorter than 15 minutes.
#
# Usage:
#   bh-cron-validate.sh '*/5 * * * * /path/job'
#   bh-cron-validate.sh --file crontab.txt
#   echo '0,15,30,45 * * * * job' | bh-cron-validate.sh --stdin
#
# Exit 0 if all lines OK; exit 1 if any rejected; exit 2 on usage error.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

bh_mkdirs

mode="args"
file=""
lines=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --file|-f) mode="file"; file="$2"; shift 2 ;;
    --stdin) mode="stdin"; shift ;;
    -h|--help)
      echo "Usage: $0 [--file crontab] [--stdin] [crontab-line...]" >&2
      exit 0
      ;;
    *) lines+=("$1"); shift ;;
  esac
done

collect_lines() {
  case "${mode}" in
    file)
      [[ -f "${file}" ]] || { echo "Missing file: ${file}" >&2; exit 2; }
      mapfile -t lines <"${file}"
      ;;
    stdin)
      mapfile -t lines
      ;;
    args)
      if ((${#lines[@]} == 0)); then
        echo "Usage: $0 [--file crontab] [--stdin] [crontab-line...]" >&2
        exit 2
      fi
      ;;
  esac
}

collect_lines

failed=0
checked=0
for raw in "${lines[@]}"; do
  line="${raw%%#*}"
  line="$(echo "${line}" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
  [[ -z "${line}" ]] && continue
  [[ "${line}" == @* ]] && {
    # @hourly/@daily etc. — @hourly is every 60m OK; @reboot OK; reject unknown dense macros
    if [[ "${line}" =~ ^@(reboot|yearly|annually|monthly|weekly|daily|midnight|hourly)([[:space:]]|$) ]]; then
      checked=$((checked + 1))
      bh_log INFO "cron OK (macro): ${line}"
      continue
    fi
    bh_log ERROR "cron REJECT unknown/dense macro: ${line}"
    failed=1
    checked=$((checked + 1))
    continue
  }

  # Standard 5-field cron
  # shellcheck disable=SC2086
  set -- ${line}
  if (($# < 6)); then
    bh_log ERROR "cron REJECT (need schedule+command): ${line}"
    failed=1
    checked=$((checked + 1))
    continue
  fi
  minute="$1"
  if bh_cron_minute_ok "${minute}"; then
    checked=$((checked + 1))
    bh_log INFO "cron OK: ${line}"
  else
    checked=$((checked + 1))
    failed=1
    bh_log ERROR "cron REJECT (<15m or unsafe minute field '${minute}'): ${line}"
  fi
done

if (( checked == 0 )); then
  bh_log ERROR "No cron lines to validate"
  exit 2
fi

if (( failed )); then
  exit 1
fi
exit 0
