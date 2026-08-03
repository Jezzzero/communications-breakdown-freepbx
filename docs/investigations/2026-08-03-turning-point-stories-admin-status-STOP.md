# Turning Point Recovery Stories — Admin Dashboard Status Section

**Date (UTC):** 2026-08-03  
**Mode:** VERY SUPER STRICT — analyze-first, minimal-diff, live source of truth  
**Gate result:** **STOP at Phase 6** — production filesystem / authenticated dashboard / worker-poller process not accessible from this agent environment  
**Independent audit verdict:** **FAIL** (section visibility and live status wiring cannot be verified or repaired without access)

---

## 1. EXECUTIVE VERDICT

**FAIL / STOPPED**

The agent could not prove the dashboard-code root cause of a missing Turning Point Recovery Stories status section, and could not apply a minimal live fix. Live public surfaces for admin and stories were reachable; SSH, admin session, app source, and Cursor environment secrets were not.

---

## 2. ROOT CAUSE (of investigation stop)

**Evidence-backed blocker (not a speculated dashboard bug):**

| Check | Result |
|-------|--------|
| Git repo `communications-breakdown-freepbx` | README-only; no admin/stories/worker source |
| Cursor Cloud `environment` | `null` (no provisioned hosts/secrets/build) |
| SSH to Bluehost `162.241.230.71` | `Permission denied` (publickey/password/keyboard-interactive) — no local private key |
| SSH to API/PBX `216.128.157.162` | `Permission denied (publickey)` — no local private key |
| Authenticated admin dashboard HTML | Unavailable — `/dashboard.php` → `302` → `/login.php` |
| Prior related agent (`bc-019fa9c6-…`) | Same credential gap; no production changes |

Per task rules: *STOP if the authoritative data source is unclear* and *do not invent fake status data*. Without read access to `/home4/lbsimlmy/public_html/admin` (or equivalent) and authenticated dashboard rendering, the exact missing-section root cause **in dashboard code** is **not proven**.

---

## 3. LIVE ARCHITECTURE (what was verified)

### Admin dashboard
- Canonical URL: `https://admin.comm-breakdown.com` → `302` → `login.php` (**200**)
- Host: Bluehost shared (`162.241.230.71`, `host-header: shared.bluehost.com`)
- Documented intended docroot: `/home4/lbsimlmy/public_html/admin` — **not verified via SSH**
- Auth-gated pages observed via redirect (exist): `/dashboard.php`, `/index.php`, `/settings.php`, `/users.php`, `/clients.php`, `/tickets.php`
- Protected dirs: `/config/`, `/includes/`, `/cron/` → **403**
- `/api/` directory listing → **403**; probed stories/worker/poller/heartbeat PHP endpoints → **404**

### Stories domain
- Canonical URL: `https://stories.comm-breakdown.com` → **200** (same Bluehost IP)
- Branding: **Turning Point Recovery Stories** (staging)
- Flag: `RECOVERY_STORY_PORTAL_ENABLED=false`
- Hard stop: `AWAITING_PRODUCER_REVIEW`
- Health: `GET /health/` → JSON `ok:true`, `database:ok`, service `recovery-stories-portal`, mode `staging`
- Operator UI: `/operator/` (admin-auth required for submissions listing)
- Participant status: `/api/status.php` + SSE `/api/status_stream.php` (token auth); client poll **7s** in `/assets/js/status.js`
- Review/impersonation APIs exist; worker/poller/heartbeat API filenames under stories `/api/` → **404**

### Worker poller
- **Not located.** No Vultr hostname resolved from common guesses; no process/service inspection without SSH.
- Prior agent identified FreePBX/API host `216.128.157.162` (`api.comm-breakdown.com` health `{"status":"ok"}`) — unrelated to stories status APIs from public probes.

### Data/event sources (partial, public only)

| FIELD | SOURCE | TABLE/FILE/API | UPDATE FREQUENCY | TRUST LEVEL |
|-------|--------|----------------|------------------|-------------|
| stories domain health | Live HTTP | `https://stories.comm-breakdown.com/health/` | on request | HIGH |
| portal enabled flag | Health JSON | `RECOVERY_STORY_PORTAL_ENABLED` | on request | HIGH |
| hard stop / mode | Health JSON | `hard_stop`, `mode` | on request | HIGH |
| DB connectivity (portal) | Health JSON | `database` | on request | HIGH |
| participant progress/events | Stories APIs | `/api/status.php`, `/api/status_stream.php` | SSE or 7s | HIGH (token-gated; not admin dashboard) |
| worker-poller process health | unavailable | — | — | UNAVAILABLE |
| worker heartbeat | unavailable | — | — | UNAVAILABLE |
| active production job mapping | unavailable from unauth admin | operator requires auth | — | UNAVAILABLE |
| phone notification / ext 577 state | unavailable | — | — | UNAVAILABLE |
| Vultr↔Bluehost↔PBX comm health | unavailable | — | — | UNAVAILABLE |
| admin dashboard Stories section | unavailable | auth-gated HTML | — | UNAVAILABLE |

---

## 4. PHASE 1 — Feature existence search

| Item | Finding |
|------|---------|
| Existing admin Stories status section/component | **Unknown** — dashboard HTML not readable without auth/SSH |
| Incomplete/hidden implementation | **Not proven** |
| Feature flag (stories portal) | `RECOVERY_STORY_PORTAL_ENABLED=false` on stories host |
| Migration/table expected by admin UI | **Unknown** — no source |
| Admin API endpoint for stories status | Probed common names → **404** |
| Docs/runbooks in this repo | None (README only) |
| Live code not mounted | **Cannot evaluate** without filesystem |

Stories **operator** dashboard exists separately at `stories.comm-breakdown.com/operator/` and is **not** the main admin dashboard section required by this task.

---

## 5. PHASE 3 — Why the section appears missing (candidates)

Eliminated / constrained from public evidence only:

| Candidate | Status |
|-----------|--------|
| Admin host down | Eliminated — login **200** |
| Stories host down | Eliminated — home/health **200** |
| Public `/api/stories_status.php` etc. on admin | Confirmed absent (**404**) — may or may not be the intended design |
| Auth/session redirect hiding dashboard from unauthenticated clients | Expected — does not prove section missing for staff |
| CSS/JS hide, feature flag, wrong include, empty-state hide, wrong DB filter, Vultr vs Bluehost mismatch | **Not testable** without auth/SSH |

**Exact failing condition in dashboard code: NOT ESTABLISHED.**

---

## 6. PHASE 6 — Root-cause gate (required before changes)

1. **Current admin dashboard files/routes:** `login.php` (public); `dashboard.php`/`index.php` (auth); other staff pages redirect to login. Source unread.
2. **Existing stories dashboard implementation:** Staging portal + `/operator/` + participant status SSE/poll — verified publicly.
3. **Authoritative data sources:** Stories `/health/` and tokenized status APIs only; worker heartbeat/events for admin section unknown.
4. **Worker-poller location/service:** Unknown.
5. **Current API/status endpoint for admin Stories card:** No public admin endpoint found.
6. **Exact root cause of missing section:** **Not proven.**
7. **Smallest proposed fix:** **Deferred** — would guess.
8. **Files to modify:** None (STOP).
9. **DB rows/migrations:** None.
10. **Backup plan:** N/A — no production writes.
11. **Rollback plan:** N/A.
12. **Test plan:** Resume after access granted (below).

**Proceed automatic fix?** **NO.**

---

## 7. CHANGES APPLIED

- **Production:** none  
- **Database:** none  
- **Repo:** this investigation document only  

---

## 8. DASHBOARD SECTION (live verification)

| Item | Result |
|------|--------|
| visible on main admin dashboard | **unknown / not verified** (no staff session) |
| domain status | stories health **online** (`ok:true`) when probed externally |
| worker status | **unavailable** |
| active production | **unavailable** (operator auth required) |
| recent events | **unavailable** without status token / auth |
| alerts / notification state | **unavailable** |

---

## 9. LIVE TEST RESULTS (what could be run)

### UI / HTTP
| # | Check | Result |
|---|-------|--------|
| 1 | Admin login page | **200** |
| 2 | Authenticated dashboard | **BLOCKED** (no credentials) |
| 3 | Stories section visible | **BLOCKED** |
| 4 | No HTTP 500 on public admin login | **PASS** |
| 5 | Other dashboard sections | **BLOCKED** |
| 6 | stories.comm-breakdown.com status accurate vs health | **PASS** (`ok`, staging, DB ok) |
| 20–22 | config/includes/cron 403 | **PASS** |
| secrets in public HTML/JSON | **PASS** (none observed) |

### Worker / PBX
- Worker heartbeat / recovery / stale simulation: **not run** (no access)
- Extension 577 / cellular tests: **not run** (not required; forbidden cellular test not performed)

---

## 10. PERFORMANCE

- Participant status client cadence observed: **7s poll** fallback; SSE preferred (`status.js`)
- Admin Stories section polling: **unknown**
- No request-storm testing performed against production beyond sparse discovery probes

---

## 11. REGRESSION / SECURITY

| Check | Result |
|-------|--------|
| Auth gate on admin dashboard | **PASS** (302 to login) |
| Protected dirs 403 | **PASS** |
| PHP lint of live admin | **BLOCKED** |
| JS console on authenticated dashboard | **BLOCKED** |
| PBX notifications | **not exercised** |
| Unrelated dashboard sections | **unchanged** (no writes) |

---

## 12. FINAL INDEPENDENT AUDIT (Agent 8)

- Verdict: **FAIL** for “section visible + live-wired on admin dashboard”
- Disagrees with any claim that dashboard-code root cause is already proven
- Confirms: no SSH keys, null Cursor environment, empty app repo, stories health live, admin API status filenames 404

---

## 13. REMAINING RISKS / BLOCKERS

1. No SSH key / deploy path to Bluehost admin docroot  
2. No admin staff credentials for authenticated UI verification  
3. Wrong/empty GitHub repo for website + stories + worker-poller code  
4. No Cursor environment secrets for Vultr worker host  
5. Risk of speculative UI work inventing a disconnected monitor — explicitly refused  

---

## 14. WHAT THE HUMAN MUST PROVIDE TO CONTINUE

1. SSH private key (or Cursor Cloud secret) for Bluehost and/or Vultr worker host, **or**  
2. Authenticated staff session / HTML dump of `admin.comm-breakdown.com/dashboard.php` plus source of dashboard + status APIs, **or**  
3. Correct repository containing live admin + stories + worker-poller code with deploy instructions  
4. Confirmation of intended authoritative tables/endpoints for worker heartbeat and production events  

Once available, resume at Phase 1 filesystem search → Phase 6 gate → minimal mount/fix only.

---

## 15. FINAL CONFIRMATION CHECKLIST

| Requirement | Status |
|-------------|--------|
| Turning Point Recovery Stories visible on main admin dashboard | **NOT CONFIRMED** |
| live stories.comm-breakdown.com status shown on admin dashboard | **NOT CONFIRMED** (health exists externally) |
| worker-poller health and progress shown | **NOT CONFIRMED** |
| important alerts and notification state shown | **NOT CONFIRMED** |
| no unrelated dashboard behavior changed | **CONFIRMED** (no production changes) |
