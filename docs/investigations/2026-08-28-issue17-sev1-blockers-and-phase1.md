# Issue #17 — SEV-1 Generic Intake: Phase 1 Status + Hard Blockers

**Date (PDT):** 2026-08-28  
**Tracking:** GitHub Issue #17 (Jezzzero/TurningPointRecovery) — **not accessible to this agent token**  
**Agent runtime repo:** Jezzzero/communications-breakdown-freepbx (wrong / non-authoritative)  
**Live host probed:** https://stories.comm-breakdown.com  

## Executive verdict

**FAIL (blocked before repair)** — Phase 1 HTTP forensics completed. Production repair, deploy, synthetic E2E, and independent validation **cannot** proceed from this Cloud Agent until the correct repository and Bluehost SSH identity are attached.

Full HTTP forensic report: `docs/investigations/2026-08-28-issue17-phase1-http-forensics.md`

---

## What Phase 1 proved (live, read-only)

### Public flow BEFORE (observed)

1. `/` = **Staging host** landing (`title` contains “Staging”), DRAFT banner, `RECOVERY_STORY_PORTAL_ENABLED=false`, links to submit/dashboard/legal/**health**
2. `/submit/` = invitation/synthetic wizard; copy names **Michelle**; hard-stop enum `AWAITING_PRODUCER_REVIEW`; `synthetic_signer` checked
3. Email verify path returns/uses **`verify_token` in browser JSON** (`wizard.js` auto-consumes)
4. Resume tokens stored in **sessionStorage** (not durable server resume UX)
5. Portal flag false → not a complete public intake for a new unrelated participant

### D-class public leaks (MUST REPAIR) — summary

| ID | Path | Leak |
|----|------|------|
| D1 | `/health/` | staging mode, portal flag, `AWAITING_PRODUCER_REVIEW`, FVA monitor internals |
| D2 | `/` | staging/DRAFT/flag on public hostname |
| D3 | `/submit/` | Michelle named; internal enum; synthetic-only |
| D4–D6 | `/operator/` + proxy JS | Michelle / Robert / Maddie labels unauthenticated |
| D7–D11 | `/review/TPR1B32CE0DB8298AD8` + review/likeness JS | real `public_id` + names in static world-readable assets |
| D12–D13 | asset filenames / CSS class names | `michelle-*`, `robert-*`, `maddie-*` |

`IMG_3096` / `IMG_3097` / `READY_FOR_*` **not** found on public HTTP pass.

### Email verification defect (Phase 5 target)

`/assets/js/wizard.js` (live):

- expects `j.verify_token` from invite start response
- immediately `fetch('/api/verify_email.php?token=' + …)`
- stores `status_token` in `sessionStorage`

This matches the forbidden “raw verification token in normal browser JSON / auto-consume” behavior.

---

## Hard blockers (environment)

| Blocker | Evidence |
|---------|----------|
| Wrong GitHub repo checkout | This agent is on `communications-breakdown-freepbx` (README stub) |
| `Jezzzero/TurningPointRecovery` inaccessible | API/clone → **404 Not Found** for installation token |
| Issue #17 inaccessible | `gh issue view 17 -R Jezzzero/TurningPointRecovery` fails |
| No Bluehost SSH | no `~/.ssh` keys; `ssh website` does not resolve / cannot auth |
| Cursor environment | `environment: null` — no injected Host website identity |
| Synthetic E2E mail recipient | not confirmed (must not email Michelle/real participants) |

Environment setup actions have been requested via Cursor for:

1. Attach **TurningPointRecovery** as primary repo  
2. SSH identity for Host `website` → `box5192.bluehost.com` / `lbsimlmy`  
3. Link Cursor Environment that already has that SSH  
4. Confirm operator-controlled synthetic email recipient  

---

## What will happen immediately after unblock

1. Clone/checkout TurningPointRecovery; read Issue #17 + branches `pr/foundation-portal`, #10–#15  
2. `ssh website` → reconcile live docroot for stories vs git  
3. Phase 2 backups (path, PDT timestamp, SHA-256 before/after)  
4. Repair D-class public leaks + implement generic intake state machine (Phases 3–15) without touching Michelle DB/media  
5. Automated tests GENERIC-INTAKE-001…021  
6. One synthetic production E2E from `/` through accepted processing handoff  
7. Independent validation agent  

---

## Michelle invariants (must hold; not yet re-verified via SSH/DB)

Do **not** change without proof:

- public_id `TPR1B32CE0DB8298AD8`
- job `tpr-27868b01-9976-424d-a6f6-9b7b606df844`
- publication NOT_AUTHORIZED / paid generation false
- existing recordings / permissions / review paths
- no new notification email to Michelle

---

## Next participant readiness (now)

**NO**

Evidence: public host still serves staging landing + flag=false + synthetic/Michelle-named submit copy; full acceptance flow for an unrelated new person is not enabled; this agent cannot deploy repairs without repo+SSH.

---

## Production changes this turn

**NONE** (read-only HTTP forensics + documentation only)
