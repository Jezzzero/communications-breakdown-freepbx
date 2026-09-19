# Comm-Breakdown agent instructions

## Authoritative Bluehost access

Always follow `.cursor/rules/bluehost-shared-hosting-access.mdc` for every Bluehost shared-hosting operation (`comm-breakdown.com`, `stories.comm-breakdown.com`, related cPanel accounts, SSH/SCP/SFTP/rsync, deploy, health-check, cron).

Use wrappers under `scripts/bluehost/` (`bh-ssh.sh`, `bh-scp.sh`, `bh-rsync.sh`, `bh-recover.sh`, `bh-cron-validate.sh`). **No fixed cooldowns.** One user-controlled multiplexed session; keep the second shell slot free for cron/emergency.

Do not invent additional conflicting Bluehost access rules.
