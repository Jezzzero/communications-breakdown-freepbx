# Phase 1 — HTTP Forensic Trace Report

**Target:** `https://stories.comm-breakdown.com`  
**Method:** Read-only HTTP (GET / HEAD; no SSH; no email sends; no authenticated operator mutations)  
**Captured:** 2026-08-28T07:16Z–07:19Z UTC  
**Artifacts:** `/tmp/stories_forensic/pages/`, `/tmp/stories_forensic/assets/`  
**Issue context:** Turning Point Recovery Stories — Issue #17  

---

## 0. Executive verdict (HTTP alone)

The public hostname is serving an **explicit staging portal** (`mode=staging`, `RECOVERY_STORY_PORTAL_ENABLED=false`) with **operator/review static assets and HTML embeds that hardcode real participant identity labels and a real submission public id**. Unauthenticated clients can read workflow enums and FVA monitor state from `/health/`, and can download JS that names Michelle Valderrama, Robert Andrew Valderrama, Maddie, and `TPR1B32CE0DB8298AD8`.

**Root causes visible from HTTP alone:**

1. **Staging/debug surface exposed on the public host** — `/` and `/submit/` advertise staging, DRAFT legal state, portal flag, and producer hard-stop enum.
2. **Unauthenticated health JSON overshares** — flag, hard_stop enum, route map, SSE path, FVA monitor internals.
3. **Operator/review client bundles ship real identity fixtures in public static JS/HTML** — names + character keys + submission public id hardcoded for unauthenticated download.
4. **Login gate does not prevent leakage of identity metadata** — `/operator/` returns 200 with embedded subject JSON before auth; `/review/<id>` embeds served labels even when access panel says “Private access required.”

`IMG_3096` / `IMG_3097` and `READY_FOR_*` were **not** observed in public HTML/JS/CSS via this pass.

---

## 1. Request path map

Base: `https://stories.comm-breakdown.com` (Apache, HTTP/2, session cookie `CBSTORIESSESS`, CSP present, `no-store` caching on app pages).

| Path | HTTP | Content-Type | Notes |
|------|------|--------------|-------|
| `/` | 200 | text/html | Staging landing; flag + DRAFT banner; links to submit/dashboard/legal/health |
| `/submit/` | 200 | text/html | Staging invitation-only wizard; posts to `/api/invite_start.php` |
| `/submit` | 301 → `/submit/` | | |
| `/invite/` | 200 | text/html | “Missing invite token” |
| `/invite/<any>` | 200 | text/html | Echoes path segment into hidden `token` form field (no server-side validity proof on GET) |
| `/verify/` | 403 | text/html (Apache) | Directory forbidden |
| `/verify/<token>` | 404 | text/html (Apache) | No app route for path tokens |
| `/api/verify_email.php?token=` | 400 | application/json | App email-verify endpoint |
| `/submission/` | 404 | text/html | App 404 (“Not Found” style short body) |
| `/submission/<token>` | 200 | text/html | “Link unavailable” for probed tokens |
| `/submission/<token>/{files,consent,status,withdraw}` | 200 | text/html | Same unavailable shell without valid token |
| `/dashboard/` | 200 | text/html | Token paste → `/submission/<token>/status` |
| `/legal/` | 200 | text/html | Draft package index v2026.07.31-draft |
| `/legal/view.php?f=<file>.md` | 200 | text/plain | Draft legal markdown publicly readable |
| `/operator/` | **200** | text/html | **Login UI + identity JSON embed (~10.8 KB) without auth** |
| `/operator/login` | 200 | text/html | Dedicated sign-in |
| `/operator/impersonate.php` | 302 | | → `/operator/login?return_to=…` |
| `/operator/submissions/` | 403 | Apache | |
| `/review/` | 404 | | |
| `/review/TPR1B32CE0DB8298AD8` | **200** | text/html | Access-denied panel **but** still embeds subject labels JSON + loads named JS |
| `/health/` | **200** | application/json | Rich staging/health payload (see §6) |
| `/health` | 301 → `/health/` | | |
| `/api/` | 403 | Apache | Directory listing blocked |
| `/api/status_stream.php` | 401 | application/json | `{"error":"unauthorized"}` |
| `/api/status.php` | 401 | application/json | `{"error":"unauthorized"}` |
| `/api/invite_start.php` | 405 GET | application/json | POST required (not exercised) |
| `/api/invite_redeem.php` | 405 GET | application/json | POST required (not exercised) |
| `/api/withdraw.php` | 200 | application/json | Policy howto JSON (no token secrets) |
| `/api/review.php` | 400/401/403 | application/json | Action-dependent; unauth blocked for data |
| `/api/impersonation.php` | 400/401 | application/json | Reveals allowed actions on bad GET |
| `/api/maddie_authorization.php` | 404 JSON | `not_eligible` | Exists |
| `/api/michelle_likeness_authorization.php` | 404/401 | | Exists; auth required with public_id |
| `/api/robert_likeness_authorization.php` | 404/401 | | Exists |
| `/api/narrator_voice.php` | 400/401 | | Exists |
| `/api/exact_likeness_permission.php` | 404/401 | | Exists |
| `/api/audit_video.php` | 405 GET | | Exists |
| `/robots.txt`, `/sitemap.xml`, `/favicon.ico` | 404 | Apache | |
| `/assets/css/*`, `/assets/js/*` | 200 | | Public static; directory index 403 |
| Common `IMG_3096`/`IMG_3097` URL guesses | 404 | | Not directly fetchable at probed paths |

### 1.1 Token probes (`TPR1B32CE0DB8298AD8` and dummies)

- `/invite/TPR1B32CE0DB8298AD8` → 200, redeem form with `token=TPR1B32CE0DB8298AD8` (same pattern for `test`, `demo`, `staging`, etc.). **GET does not prove invite validity.**
- `/submission/TPR1B32CE0DB8298AD8` (+ files/consent/status/withdraw) → 200 “Link unavailable” (same as dummy tokens). **Not a live status-token.**
- Hardcoding of `TPR1B32CE0DB8298AD8` in **review/operator JS** independently confirms it as a known **submission public_id** fixture (see §3).

---

## 2. String scan results (case-insensitive)

Scanned: downloaded HTML pages, legal markdown, CSS, JS under `/tmp/stories_forensic/{pages,assets}`.

| String | Found? | Primary locations | Class |
|--------|--------|-------------------|-------|
| Michelle | **YES** | `/submit/`, `/operator/` JSON+JS, `/review/...` labels, `/assets/js/*` (proxy, michelle-likeness, character-photos, review), `/assets/css/operator.css` class names | **D** (public identity) / B intent for operator UI |
| Valderrama | **YES** | `/operator/` embed, `operator-proxy-contribution.js`, `proxy-photo-review.js`, review page JSON | **D** |
| Robert | **YES** | Same identity embeds + robert-likeness JS/CSS + FVA/character-photos copy | **D** |
| Maddie | **YES** | Same + maddie-authorization.js/css + review.js special-cases | **D** |
| TPR1B32CE0DB8298AD8 | **YES** | Hardcoded in `review.js`, `michelle-likeness-authorization.js`, `robert-likeness-authorization.js`; also echoed on `/invite/<token>` GET | **D** (public_id in static JS) |
| IMG_3096 | **NO** | — | — |
| IMG_3097 | **NO** | — | — |
| synthetic | **YES** | `/`, `/submit/`, `/legal/`, legal drafts, operator CSS `.row-synthetic` / `.badge-synthetic` | **C** (staging fixture language) / partial **D** on public marketing surface |
| staging | **YES** | Title/body on `/`, `/submit/`, `/health/` `mode`, legal drafts | **D** if host is treated as production; **C** if intentionally public staging |
| DRAFT | **YES** | Near-universal banner + legal package | **C**/staging disclosure; **D** if production hostname should not show draft consent |
| AWAITING_PRODUCER | **YES** | `/submit/` (`AWAITING_PRODUCER_REVIEW`), `/health/` `hard_stop` | **D** (internal workflow enum to public) |
| READY_FOR_ | **NO** | — | — |
| FVA | **YES** | operator-proxy JS copy; `.fva-banner*` in review.css; health key `final_visual_authorization_monitor`; FVA JS module | **D** (monitor state on `/health/`); B for auth’d review UI |
| portal flag | **YES** | `/submit/` checkbox label text | **D**/C staging UX |
| RECOVERY_STORY_PORTAL_ENABLED | **YES** | `/`, `/submit/`, `/invite/*`, `/health/` | **D** (flag leakage) |

### Related non-requested but relevant hardcodes

- `IMG_0723` filename special-case and `img_0699_auto_bound` in `/assets/js/final-visual-authorization.js` (not IMG_3096/3097).
- Character keys: `CHAR_MICHELLE_SELF`, `CHAR_ROBERT_VALDERRAMA`, `CHAR_MADDIE`, legacy `CHAR_ROBERT_BALDURAMA`, `CHAR_AUDRINA`.

---

## 3. Hit classification detail

Legend: **A** participant-private legitimate · **B** operator-only legitimate · **C** test fixture · **D** generic/public leak MUST REPAIR

### D — MUST REPAIR (public / unauthenticated)

| # | Path / asset | What leaks | Why D |
|---|--------------|------------|-------|
| D1 | `/health/` | `mode=staging`, `RECOVERY_STORY_PORTAL_ENABLED`, `hard_stop=AWAITING_PRODUCER_REVIEW`, route inventory, SSE path, DB ok, **FVA monitor** `{monitoring,complete,partial,notified,reason,updated_at}` | Unauth internal ops telemetry + enums |
| D2 | `/` | Staging host copy, DRAFT banner, `RECOVERY_STORY_PORTAL_ENABLED=false`, links into operator-adjacent surfaces | Public host discloses non-production / flag state |
| D3 | `/submit/` | “No **Michelle** production recording…”, synthetic signer required, `AWAITING_PRODUCER_REVIEW`, portal flag in banner | Participant first name + workflow enum on public intake |
| D4 | `/operator/` (unauth 200) | JSON `#producer-proxy-served-subjects` with full legal names; default displayName `Michelle Valderrama`; michelle test-review JS | Operator identity roster before authentication |
| D5 | `/assets/js/operator-proxy-contribution.js` | Hardcoded `SERVED_SUBJECT_OPTIONS` with Michelle/Robert/Maddie full labels | Static public bundle |
| D6 | `/assets/js/proxy-photo-review.js` | Same subject labels + given_name copy | Static public bundle |
| D7 | `/review/TPR1B32CE0DB8298AD8` | Even with “Private access required”, embeds `#proxy-photo-review-served-labels` naming all three subjects; loads michelle/maddie/robert JS | Review shell leaks identity metadata without session |
| D8 | `/assets/js/review.js` | `publicId === 'TPR1B32CE0DB8298AD8'` Maddie-complete special case | Real submission public_id in world-readable JS |
| D9 | `/assets/js/michelle-likeness-authorization.js` | `eligible()` requires `publicId === 'TPR1B32CE0DB8298AD8'` | Same |
| D10 | `/assets/js/robert-likeness-authorization.js` | Gate on `publicId === 'TPR1B32CE0DB8298AD8'` | Same |
| D11 | `/assets/js/character-photos-needed.js` | Whitelist + UX strings naming Robert/Maddie | Public documentary subject mapping |
| D12 | Public asset **filenames** | `michelle-likeness-authorization.js`, `maddie-authorization.js`, `robert-likeness-authorization.js`, `maddie-authorization.css`, etc. | Participant names in URL path of public static files |
| D13 | `/assets/css/operator.css` | `.michelle-pin-panel`, `.btn-michelle-primary`, `.row-michelle`, `.badge-michelle` | Name-bearing selectors publicly downloadable |

### C — Test / staging fixtures (expected on a true staging host; still wrong if this DNS is “production”)

| Path | Evidence |
|------|----------|
| `/submit/` | `synthetic@example.test`, `synthetic_signer` checkbox default checked |
| `/legal/*` | Explicit “staging and synthetic testing only / not legally operative” |
| Operator CSS | `.row-synthetic`, `.badge-synthetic` |
| FVA JS | `IMG_0723` / `img_0699_auto_bound` photo-binding heuristics |

### B — Operator-only legitimate (behavior OK if auth-gated; currently partially leaked via D4–D13)

| Path | Evidence |
|------|----------|
| `/api/review.php?*` | Returns `review_access_required` / `operator_required` without session |
| `/api/impersonation.php?action=status` | `operator_authentication_required` |
| `/operator/impersonate.php` | 302 to login |
| `/operator/login` | Auth form only (no subject roster in body) |

### A — Participant-private legitimate patterns

| Path | Evidence |
|------|----------|
| `/submission/<token>/*` | Invalid/unknown tokens → generic “Link unavailable” (no data oracle on probed values) |
| `/api/status.php`, `/api/status_stream.php` | 401 without status token |
| `/dashboard/` | Client-side redirect helper only; no data |

---

## 4. Public flow capture: `/` and `/submit/`

### 4.1 `/` (staging host landing)

- Title: **“Turning Point Recovery Stories — Staging”**
- Brand + tagline + trust chips (“Private by default”, “No public YouTube…”, “Legal drafts pending review”)
- Panel: **“Staging host”** — “Operator-accessible staging… Public legally operative consent is not enabled.”
- Banner: `DRAFT — LEGAL REVIEW REQUIRED BEFORE PRODUCTION USE`
- CTAs: `/submit/` (flag-gated wizard), `/dashboard/`, `/legal/`, `/health/`
- Flag line: `RECOVERY_STORY_PORTAL_ENABLED=false`
- **Not** an intended production public intake home; explicitly staging.

### 4.2 `/submit/` (staging invitation-only wizard)

- Banner includes `RECOVERY_STORY_PORTAL_ENABLED=false`
- Copy: live legally operative intake **disabled**; synthetic signers only; **“No Michelle production recording until synthetic live Drive test passes.”**
- Pipeline hard stop displayed: `AWAITING_PRODUCER_REVIEW`
- Wizard steps UI: Welcome → Verify → Details → Upload → Consent → Sign → Review → Status
- Form POST target: `/api/invite_start.php` with CSRF + email + `synthetic_signer=1` (checked)
- Client (`/assets/js/wizard.js`): expects JSON including `verify_token`, then GETs `/api/verify_email.php?token=…`, and stores `submission_public_id` / `status_token` in `sessionStorage` if present
- **Intended production intake:** not enabled. **Current public flow:** staging/synthetic operator exercise path exposed on the public hostname.

**Contrast — intended vs observed**

| Aspect | Intended (from page copy) | Observed on public host |
|--------|---------------------------|-------------------------|
| Portal flag | Enabled only after legal review | `false`, advertised |
| Signers | Real participants after enablement | Synthetic required |
| Michelle production | Blocked until Drive test | Named explicitly on public page |
| Consent docs | Legally operative | Draft package at `/legal/` |

---

## 5. APIs: tokens & workflow enums to unauthenticated clients

### 5.1 Confirmed unauthenticated JSON disclosures

| Endpoint | Status | Payload concern |
|----------|--------|-----------------|
| `GET /health/` | 200 | Flag, `hard_stop` enum, routes, FVA monitor fields, DB status |
| `GET /api/withdraw.php` | 200 | Withdrawal policy + howto mentioning `status_token` / `resume_token` (no live secrets) |
| `GET /api/impersonation.php` | 400 | `allowed:["status","start","end"]` action enum |
| `GET /api/verify_email.php` | 400 | `missing_token` / `invalid_or_expired` (oracle: token format tried) |
| `GET /api/status_stream.php` | 401 | Safe error only |
| `GET /api/status.php` | 401 | Safe error only |
| `GET /api/review.php?action=admin_result&public_id=TPR…` | 401 | `review_access_required` (no raw review body) |
| `GET /api/review.php?action=producer_proxy_status&public_id=TPR…` | 403 | `operator_required` |
| Likeness / maddie / exact_likeness APIs with public_id | 401 | Auth required |
| `GET /api/narrator_voice.php?public_id=TPR…` | 401 | `auth_required` |

### 5.2 Token return contracts inferred from public JS (POST not executed)

Per `/assets/js/wizard.js` and invite redeem inline script, successful responses are designed to return to the browser:

- `verify_token` (then immediately consumed via GET verify_email)
- `status_token` / resume token
- `submission_public_id`
- path map (`submission_files_path` / `paths.files`)

These are participant-bearer tokens by design (class **A** when gated by email invite). **Not live-captured** here (no POSTs that could send mail or mutate). Risk: wizard currently dumps full JSON into a visible `<pre id="out">`, which would display raw tokens on screen if start succeeds.

### 5.3 No raw photo binary / IMG_3096–3097 via unauth HTTP

Character photo preview endpoints require review access. Guessed static image URLs 404. Filename `IMG_3096`/`IMG_3097` absent from public bundles (other IMG_* fixtures exist in FVA JS).

---

## 6. Health JSON fields

`GET /health/` → **200 application/json** (pretty-printed artifact: `/tmp/stories_forensic/health_pretty.json`)

| Field | Example / observed | Sensitivity |
|-------|-------------------|-------------|
| `ok` | `true` | Low |
| `service` | `recovery-stories-portal` | Low |
| `mode` | **`staging`** | **High — env disclosure** |
| `RECOVERY_STORY_PORTAL_ENABLED` | **`"false"`** | **High — feature flag** |
| `hard_stop` | **`AWAITING_PRODUCER_REVIEW`** | **High — workflow enum** |
| `routes` | `/`, `/submit`, `/invite/<token>`, `/submission/<token>/{files,consent,status,withdraw}` | Medium — attack surface map |
| `progress.bar_label` | `Pre-Review Processing` | Medium |
| `progress.sse` | `/api/status_stream.php` | Medium |
| `progress.final_video_complete` | `false` | Medium (pipeline state) |
| `time_utc` | request time | Low |
| `database` | `ok` | Medium |
| `final_visual_authorization_monitor` | `{ok, monitoring:active, complete:false, partial:true, notified:false, reason:partial_completion_no_notify, updated_at}` | **High — FVA internal state** |

**Assessment:** `/health/` is not a minimal liveness probe; it is an unauthenticated staging/ops dashboard JSON document. Classify **D**.

---

## 7. Artifact index (key bodies)

Saved under `/tmp/stories_forensic/pages/`:

- `index.html`, `submit.html`, `dashboard.html`, `legal.html`, `invite_root.html`
- `operator.html`, `operator_login.html`
- `health.json`, `api_withdraw.json`, `api_impersonation_get.json`, `api_status_stream_unauth.json`
- `review_TPR1B32CE0DB8298AD8.html`
- `invite_TPR1B32CE0DB8298AD8.html`, submission shells
- Legal drafts `legal_*.md`
- Snippets: `snippet_fva_img.txt`, `snippet_review_tpr.txt`, `snippet_michelle_tpr.txt`

Assets under `/tmp/stories_forensic/assets/`: `wizard.js`, `review.js`, `status.js`, `operator-proxy-contribution.js`, `proxy-photo-review.js`, `michelle-likeness-authorization.js`, `robert-likeness-authorization.js`, `maddie-authorization.js`, `final-visual-authorization.js`, `character-photos-needed.js`, related CSS.

Probe logs: `path_probe.txt`, `token_probe.txt`, `ext_probe.txt`, `api_discovered.txt`, `string_hits.txt`.

---

## 8. Constraints honored

- Read-only HTTP only (no SSH)
- No production modifications
- No emails sent (`invite_start` / redeem POSTs not performed)
- No authenticated operator login or impersonation/start mutations
- GET probes only against mutating endpoints

---

## 9. D-class leak path checklist (repair queue)

1. `/health/`
2. `/`
3. `/submit/`
4. `/operator/` (unauthenticated HTML/JSON embed)
5. `/assets/js/operator-proxy-contribution.js`
6. `/assets/js/proxy-photo-review.js`
7. `/review/TPR1B32CE0DB8298AD8` (and likely any `/review/<public_id>` shell)
8. `/assets/js/review.js` (hardcoded `TPR1B32CE0DB8298AD8`)
9. `/assets/js/michelle-likeness-authorization.js`
10. `/assets/js/robert-likeness-authorization.js`
11. `/assets/js/character-photos-needed.js`
12. Public name-bearing asset paths: `/assets/js/michelle-likeness-authorization.js`, `/assets/js/maddie-authorization.js`, `/assets/js/robert-likeness-authorization.js` (+ matching CSS)
13. `/assets/css/operator.css` (michelle/synthetic class names)

---

*End of Phase 1 HTTP forensic report.*
