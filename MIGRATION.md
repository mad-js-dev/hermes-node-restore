# AWS node migration: t3.micro -> t4g.small (free trial through Dec 31, 2027)

Why: t4g.small = 2 GB RAM + $0/instance (750 free h/month via T4g trial, eu-north-1
included, runs until 2027-12-31 per official EC2 FAQ). Also removes the OOM crashes.
The trial charges only surplus CPU-credit bursts (~cents) and auto-bills On-Demand
from Jan 1, 2028 with a 7-day warning email.

## What is already done (by Hermes, on the old box)
- Backup tarball pushed to private repo `mad-js-dev/hermes-node-restore`,
  release tag `v1` (contains: hermes state/memory/skills/plugins/config + wikis +
  personal-site-app with uncommitted changes + design-explore + bin scripts).
- `restore-arm64.sh` in the same repo (does: apt, gh auth check, payload download,
  data layout, 4G swap, arm64 hermes install, gateway start).

## What YOU do in the AWS console (5 minutes)
1. **Stop the old box** — do NOT terminate: EC2 -> Instances -> select the t3.micro
   (i-07a5b5bad8795eb01) -> Instance state -> **Stop instance**.
2. **Launch replacement**: Launch instance:
   - AMI: **Ubuntu Server 26.04 LTS (arm64)** — use the Architecture filter "arm64"
   - Type: **t4g.small**
   - Key pair: the SAME one you use today
   - Network: same VPC + subnet, **same security group** as the old box
   - Storage: root **20 GB gp3**
   - Launch, then note the new public IP.
3. **SSH in**: `ssh ubuntu@NEW_IP`
4. **gh auth once**: `gh auth login` (GitHub.com -> HTTPS -> Login with browser/device code)
5. **Restore**: `gh repo clone mad-js-dev/hermes-node-restore ~/restore && bash ~/restore/restore-arm64.sh`
6. Wait for "DONE" — the gateway comes up and the Discord bot returns on its own.
7. One extra line after DONE: `npx -y vercel@latest login` (device link, ~1 min)
   — the backup predates the Vercel setup, so re-auth the CLI. All Vercel state
   (project, git connection, auto-deploys) lives server-side and survives.

## Rollback
Start the old t3.micro again (it is untouched, volume intact). Note: public IPs
change every time an instance stops — nothing here depends on a fixed IP.

## Retirement (after ~2 weeks of stable running)
Terminate the old t3.micro instance, then delete its root EBS volume so no idle
disk bills against credits.

## Free-run reminders
- Keep account on "Paid plan" if it was a Free-plan signup (Free plan auto-suspends
  ~6 months after account creation; upgrading is immediate and free, credits apply).
- Check Billing -> Credits for the actual credit expiry date.
- EBS root 20 GB + no idle extra volumes.
