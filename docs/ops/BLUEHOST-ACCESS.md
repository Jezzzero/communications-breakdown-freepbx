# Bluehost access (ops index)

**Authoritative Cursor rule:** `.cursor/rules/bluehost-shared-hosting-access.mdc` (`alwaysApply: true`)

**Wrappers:** `scripts/bluehost/`

| Script | Purpose |
|--------|---------|
| `bh-ssh.sh` | Locked, multiplexed remote command |
| `bh-scp.sh` | Serialized SCP on same ControlMaster |
| `bh-rsync.sh` | Serialized rsync-over-SSH |
| `bh-recover.sh` | Stale ControlMaster/socket recovery (**no cooldown**) |
| `bh-lock.sh` | Lock status / acquire helper |
| `bh-cron-validate.sh` | Reject cron &lt; 15 minutes |
| `bh-checkpoint.sh` | Local checkpoint + SHA-256 for resume |

**Tests:** `scripts/bluehost/tests/run-tests.sh`

This document does not replace the Cursor rule; it only points to it.
