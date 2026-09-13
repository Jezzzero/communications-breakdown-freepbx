# Gmail PBX Poller — Access STOP (FreePBX moved to 192.168.1.199)

**Date (UTC):** 2026-09-13  
**Agent:** Cloud Agent `bc-01a09a30-668b-7b1f-8a70-11b261585d2b`  
**Repo checked out:** `Jezzzero/communications-breakdown-freepbx` (README stub only)  
**Production changes:** **NONE**

---

## EXECUTIVE_VERDICT

**FAIL (blocked before repair)** — FreePBX address update acknowledged; production poller filesystem, queue, escalation code, Gmail auth, and Tests A–T remain unreachable from this Cloud Agent VM.

---

## OPERATOR UPDATE APPLIED

| Item | Value | Evidence class |
|------|-------|----------------|
| FreePBX location (new) | `192.168.1.199` | Operator statement (this turn) |
| FreePBX location (old / still in proxy) | `10.43.1.199:443` | Live Bluehost proxy 502 body |

---

## PROVEN REACHABILITY

### From this Cloud Agent VM (`cursor`, `172.30.0.2`)

| Target | Result |
|--------|--------|
| `192.168.1.199` ping | 100% loss |
| `192.168.1.199` TCP 22/80/443/5038 | closed/unreachable |
| `10.43.1.199` ping | 100% loss |
| `10.43.1.199` HTTPS | timeout / stall |
| `~/.ssh` | **MISSING** (no keys, no config) |
| `ssh website` | hostname does not resolve |
| `lbsimlmy@box5192.bluehost.com` | Host key verification / no identity |

### Bluehost phone proxy (live)

`https://phone.comm-breakdown.com/` → **HTTP 502**:

```
Proxy Error: Unable to connect to FreePBX server at 10.43.1.199:443
Error: Connection timed out after 10001 milliseconds

Set includes/freepbx_proxy_backend_20260324.php with a host Bluehost can reach (tunnel URL, public IP, etc.).
```

**Conclusion:** Bluehost still targets the **previous** FreePBX address. Operator move to `192.168.1.199` is **not** reflected in the public proxy config. Updating that file requires Bluehost SSH (Host `website` / `lbsimlmy@box5192.bluehost.com`), which this VM does not have.

### Related public hosts (not FreePBX LAN)

| Host | IP | Notes |
|------|-----|-------|
| `comm-breakdown.com` / Bluehost | `162.241.230.71` | website/admin/stories/phone proxy |
| `api.comm-breakdown.com` | `216.128.157.162` (Choopa/Vultr) | `/health` → `{"status":"ok"}`; other probed poller paths → `{"error":"NOT_FOUND"}`; SSH :22 open, **publickey denied** (no local key) |

---

## INVESTIGATION GATES (A–I) — STATUS

| Gate | Status | Detail |
|------|--------|--------|
| A Poller source inventory | **BLOCKED** | No production FS; repo is README-only |
| B Queue/state mechanism | **BLOCKED** | Unreachable |
| C Support-ticket path | **BLOCKED** | Unreachable |
| D Online-application path | **BLOCKED** | Unreachable |
| E TPR path | **BLOCKED** | Unreachable |
| F Gmail capability | **BLOCKED** | Auth status cannot be inspected on live host → report **MISSING** from this VM’s perspective (production may differ) |
| G Escalation 595→cell | **BLOCKED** | Unreachable |
| H Delay/sleep search | **BLOCKED** | Unreachable |
| I Dedupe logic | **BLOCKED** | Unreachable |

---

## WHAT WAS NOT DONE (by design)

- No production file edits
- No backups (no reachable production files)
- No Gmail ingestion implementation
- No Asterisk reload/restart
- No secret values printed
- No fabricated PASS evidence

---

## HARD BLOCKERS TO UNBLOCK REPAIR

Do **one** of the following (preferred order):

1. **Re-run this task on Markus’s Mac Studio private worker** (LAN peer to `192.168.1.199`), with SSH identity to FreePBX.
2. **Attach a Cursor Environment** that injects:
   - network path to `192.168.1.199` (VPN / Tailscale / tunnel)
   - FreePBX SSH private key
   - Bluehost `website` SSH private key (to update `includes/freepbx_proxy_backend_20260324.php` and inspect website-side poller pieces if any)
3. Provide a **Bluehost-reachable** FreePBX URL/IP (public or tunnel) and SSH access, then update the proxy backend away from `10.43.1.199`.

Optional if production does not already store Gmail credentials on FreePBX: inject Gmail OAuth client/token via Environment secrets (status verification only; never paste into chat).

Environment setup actions were already filed via Cursor for LAN access + SSH identities + optional Gmail secrets.

---

## IMMEDIATE NEXT CHECKS AFTER UNBLOCK

```bash
# From LAN / tunnel-capable host
ping -c2 192.168.1.199
curl -skI --max-time 5 https://192.168.1.199/
ssh -o BatchMode=yes root@192.168.1.199 'hostname; whoami'

# On FreePBX — locate poller (read-only)
sudo find /var/lib/asterisk /etc/asterisk /var/www /home /opt /usr/local -iname '*poller*' 2>/dev/null
sudo crontab -l; ls /etc/cron.* 2>/dev/null
# Then inventory notification sources, queue, 595 escalation, Gmail auth PRESENT/MISSING only
```

Bluehost proxy correction (only after backup+hash on live file):

```bash
ssh website 'ls -la ~/public_html/phone/includes/freepbx_proxy_backend_20260324.php 2>/dev/null || find ~ -name freepbx_proxy_backend_20260324.php 2>/dev/null'
```

Exact path must be proven live before any edit.

---

## FINAL_STATEMENT

FreePBX is stated at 192.168.1.199 but remains unreachable from this Cloud Agent, while Bluehost still proxies to 10.43.1.199, so Gmail poller repair cannot begin until LAN/SSH access is attached.
