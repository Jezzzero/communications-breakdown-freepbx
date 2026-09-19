#!/usr/bin/env bash
# Bluehost access policy tests (no live Bluehost connection required).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BH="${ROOT}/bluehost"
# shellcheck source=../lib/common.sh
source "${BH}/lib/common.sh"

PASS=0
FAIL=0
assert_eq() {
  local name="$1" got="$2" want="$3"
  if [[ "${got}" == "${want}" ]]; then
    echo "PASS ${name}"
    PASS=$((PASS + 1))
  else
    echo "FAIL ${name}: got='${got}' want='${want}'"
    FAIL=$((FAIL + 1))
  fi
}
assert_ok() {
  local name="$1"; shift
  if "$@" >/dev/null 2>&1; then
    echo "PASS ${name}"
    PASS=$((PASS + 1))
  else
    echo "FAIL ${name}"
    FAIL=$((FAIL + 1))
  fi
}
assert_fail() {
  local name="$1"; shift
  if "$@" >/dev/null 2>&1; then
    echo "FAIL ${name} (expected failure)"
    FAIL=$((FAIL + 1))
  else
    echo "PASS ${name}"
    PASS=$((PASS + 1))
  fi
}

TMP="$(mktemp -d)"
export BH_STATE_DIR="${TMP}/state"
bh_mkdirs
trap 'rm -rf "${TMP}"' EXIT

echo "=== cron interval validation ==="
assert_ok "cron */15 accepted" "${BH}/bh-cron-validate.sh" '*/15 * * * * /bin/true'
assert_ok "cron 0,15,30,45 accepted" "${BH}/bh-cron-validate.sh" '0,15,30,45 * * * * /bin/true'
assert_ok "cron @hourly accepted" "${BH}/bh-cron-validate.sh" '@hourly /bin/true'
assert_fail "cron */5 rejected" "${BH}/bh-cron-validate.sh" '*/5 * * * * /bin/true'
assert_fail "cron */10 rejected" "${BH}/bh-cron-validate.sh" '*/10 * * * * /bin/true'
assert_fail "cron * rejected" "${BH}/bh-cron-validate.sh" '* * * * * /bin/true'
assert_fail "cron 0,5,10 rejected" "${BH}/bh-cron-validate.sh" '0,5,10 * * * * /bin/true'

echo "=== transport failure classifier ==="
assert_ok "detect connection reset" bash -c 'bh_is_transport_failure "Connection reset by peer"'
assert_ok "detect broken pipe" bash -c 'bh_is_transport_failure "broken pipe"'
assert_ok "detect stale mux" bash -c 'bh_is_transport_failure "Control socket connect(...): No such file or directory"'
assert_fail "non-transport not matched" bash -c 'bh_is_transport_failure "Permission denied (publickey)."'

echo "=== no fixed cooldown in wrappers ==="
if grep -RInE 'sleep[[:space:]]+(600|1800|3600)|cooldown|10[[:space:]]*min|30[[:space:]]*min' \
  "${BH}" --include='*.sh' | grep -v 'tests/' | grep -v 'sleep 3600' >/tmp/bh-cooldown-hits.txt 2>/dev/null; then
  # Allow the lock holder's idle sleep 3600 in bh-lock.sh only if marked; treat as FAIL if cooldown language exists
  if grep -iE 'cooldown|sleep[[:space:]]+600|sleep[[:space:]]+1800' /tmp/bh-cooldown-hits.txt >/dev/null 2>&1; then
    echo "FAIL cooldown artifacts found:"
    cat /tmp/bh-cooldown-hits.txt
    FAIL=$((FAIL + 1))
  else
    echo "PASS no fixed cooldown sleeps/language in wrappers"
    PASS=$((PASS + 1))
  fi
else
  echo "PASS no fixed cooldown sleeps/language in wrappers"
  PASS=$((PASS + 1))
fi
# Explicit: recover must not sleep
if grep -nE 'sleep ' "${BH}/bh-recover.sh" >/dev/null 2>&1; then
  echo "FAIL bh-recover.sh contains sleep"
  FAIL=$((FAIL + 1))
else
  echo "PASS bh-recover.sh has no sleep"
  PASS=$((PASS + 1))
fi

echo "=== stale socket removal ==="
sock="$(bh_control_path website)"
mkdir -p "$(dirname "${sock}")"
# Fake stale socket file (not a live mux)
echo stale >"${sock}"
# Not a socket — recover should remove
"${BH}/bh-recover.sh" website "stale socket test" >/dev/null 2>&1 || true
if [[ ! -e "${sock}" ]]; then
  echo "PASS stale control path removed"
  PASS=$((PASS + 1))
else
  echo "FAIL stale control path still present"
  FAIL=$((FAIL + 1))
fi

echo "=== lock serialization ==="
lock="$(bh_lock_path website)"
(
  flock -x 9
  # Hold lock briefly while second acquire must fail with flock -n
  sleep 1
) 9>"${lock}" &
holder_pid=$!
sleep 0.2
if flock -n "${lock}" true 2>/dev/null; then
  # Might race if first exited; retry with longer hold
  (
    flock -x 9
    sleep 2
  ) 9>"${lock}" &
  holder_pid=$!
  sleep 0.3
fi
if flock -n "${lock}" true 2>/dev/null; then
  echo "FAIL lock should be held by background process"
  FAIL=$((FAIL + 1))
else
  echo "PASS lock blocks parallel acquire"
  PASS=$((PASS + 1))
fi
wait "${holder_pid}" || true
if flock -n "${lock}" true 2>/dev/null; then
  echo "PASS lock released after holder exit"
  PASS=$((PASS + 1))
else
  echo "FAIL lock still held after holder exit"
  FAIL=$((FAIL + 1))
fi

echo "=== checkpoint resume hashes ==="
echo alpha >"${TMP}/a.txt"
"${BH}/bh-checkpoint.sh" save t1 "${TMP}/a.txt" >/dev/null
h1="$(bh_sha256_file "${TMP}/a.txt")"
echo beta >"${TMP}/a.txt"
h2="$(bh_sha256_file "${TMP}/a.txt")"
if [[ "${h1}" != "${h2}" ]]; then
  echo "PASS checkpoint detects hash change opportunity"
  PASS=$((PASS + 1))
else
  echo "FAIL hashes unexpectedly equal"
  FAIL=$((FAIL + 1))
fi
# restore from checkpoint file and verify match
cp -a "${BH_CHECKPOINT_DIR}/t1/files/a.txt" "${TMP}/a.txt"
got="$(bh_sha256_file "${TMP}/a.txt")"
assert_eq "checkpoint restore hash" "${got}" "${h1}"

echo "=== single-session policy helpers ==="
assert_ok "website is bluehost target" bash -c 'bh_is_bluehost_target website'
assert_ok "stories host is bluehost" bash -c 'bh_is_bluehost_target stories.comm-breakdown.com'
assert_fail "vultr api not bluehost" bash -c 'bh_is_bluehost_target api.comm-breakdown.com'
assert_fail "random host rejected" bash -c 'bh_is_bluehost_target example.com'

echo "=== ControlMaster opts present ==="
opts="$(bh_ssh_base_opts website)"
if [[ "${opts}" == *ControlMaster=auto* && "${opts}" == *ControlPath=* ]]; then
  echo "PASS ControlMaster auto + ControlPath set"
  PASS=$((PASS + 1))
else
  echo "FAIL ssh base opts missing ControlMaster/ControlPath: ${opts}"
  FAIL=$((FAIL + 1))
fi

echo "=== parallel wrapper lock (simulated) ==="
# Two flock holders cannot both enter critical section
counter="${TMP}/counter"
echo 0 >"${counter}"
worker() {
  local lockf="$1"
  (
    flock -x 9
    n="$(cat "${counter}")"
    sleep 0.3
    echo $((n + 1)) >"${counter}"
  ) 9>"${lockf}"
}
worker "${lock}" &
worker "${lock}" &
wait
final="$(cat "${counter}")"
assert_eq "serialized counter increments" "${final}" "2"

echo
echo "RESULT pass=${PASS} fail=${FAIL}"
if (( FAIL > 0 )); then
  exit 1
fi
exit 0
