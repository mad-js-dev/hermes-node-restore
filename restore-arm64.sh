#!/bin/bash
# restore-arm64.sh — restore Hermes node data onto the NEW t4g.small (arm64) instance.
# Run as ubuntu (no sudo needed to launch; script sudo's internally where allowed).
set -euo pipefail

fail() { echo "FATAL: $*" >&2; exit 1; }

echo "== 0/8 sanity =="
[ "$(uname -m)" = "aarch64" ] || fail "not running on arm64 (uname -m = $(uname -m)) — this script is for the new t4g.small box"
[ "$(whoami)" = "ubuntu" ] || fail "run as the 'ubuntu' user"

echo "== 1/8 apt packages (git, gh) =="
sudo apt-get update -q
sudo apt-get install -y -q git gh

echo "== 2/8 gh auth =="
if [ -f "$HOME/.config/gh/hosts.yml" ]; then
  echo "gh token restored from backup — skipping interactive login"
else
  echo "NOTE: no saved token found. Run:  gh auth login   (choose GitHub.com, HTTPS, browser device flow),"
  echo "then re-run this script."
  exit 2
fi

echo "== 3/8 download migration payload =="
mkdir -p "$HOME/migrate"
cd "$HOME/migrate"
gh release download v2 --repo mad-js-dev/hermes-node-restore --clobber || fail "gh release download failed — check gh auth status"

ARCHIVE="$(ls -t migrate-*.tar.gz 2>/dev/null | head -1 || true)"
[ -n "$ARCHIVE" ] || fail "no migrate-*.tar.gz in $HOME/migrate"
echo "payload: $ARCHIVE"

echo "== 4/8 extract payload =="
# Payload lands as: migrate/payload/{.hermes,.config,.gitconfig,wikis,wiki-repo,design-explore,personal-site-app,bin}
tar -xzf "$ARCHIVE"
[ -d "$HOME/migrate/payload/home/ubuntu" ] || fail "unexpected tar layout (no payload/home/ubuntu)"

echo "== 5/8 lay data into place =="
R="$HOME/migrate/payload/home/ubuntu"
# hermes home: state DBs (clean sqlite copies), then everything else
cp -a "$R/MIGRATE/payload/state.db"  "$HOME/.hermes/state.db"
cp -a "$R/MIGRATE/payload/kanban.db" "$HOME/.hermes/kanban.db"
cp -a "$R/MIGRATE/payload/projects.db" "$HOME/.hermes/projects.db"
rm -f "$HOME/.hermes/state.db-wal" "$HOME/.hermes/state.db-shm" || true
rm -f "$HOME/.hermes/kanban.db-wal" "$HOME/.hermes/kanban.db-shm" "$HOME/.hermes/kanban.db.init.lock" "$HOME/.hermes/kanban.db.dispatch.lock" || true
rm -f "$HOME/.hermes/projects.db-wal" "$HOME/.hermes/projects.db-shm" || true
# runtime state files that must never be restored stale
rm -f "$HOME/.hermes/gateway.pid" "$HOME/.hermes/gateway.lock" "$HOME/.hermes/gateway.sock" \
      "$HOME/.hermes/.hermes-update-in-progress.lock" "$HOME/.hermes/.restart_pending.json" \
      "$HOME/.hermes/gateway-starts.log" || true
# everything else under hermes home (rsync so it merges over a fresh install)
for d in memories skills plugins plugin-data platforms hooks cron pairing pending_messages pending gateway gateway-connections.json gateway_state.json channel_directory.json discord_threads.json cloud_install_accounts.json state sessions source-checks shared lsp backups terminal-sessions logs runtime processes.json spawn-ledger.json SOUL.md auth.json auth.lock .env .env.lock config.yaml config.yaml.lock .hermes_history .skills_prompt_snapshot.json models_dev_cache.json kanban .curator_backups .disk_reserve; do
  if [ -e "$R/.hermes/$d" ]; then cp -a "$R/.hermes/$d" "$HOME/.hermes/" ; fi
done
mkdir -p "$HOME/.hermes"
# home dirs
cp -a "$R/.gitconfig" "$HOME/.gitconfig"
cp -a "$R/.config/." "$HOME/.config/" 2>/dev/null || true
cp -a "$R/bin" "$HOME/" 2>/dev/null || true
mkdir -p "$HOME/bin"
ln -sf "$HOME/wiki-repo/tools/wiki-search.py" "$HOME/bin/wiki-search" 2>/dev/null || true
for d in wikis wiki-repo design-explore personal-site-app; do
  rm -rf "$HOME/$d"
  cp -a "$R/$d" "$HOME/$d"
done

echo "== 6/8 swap 4G =="
if ! swapon --show | grep -q / ; then
  sudo fallocate -l 4G /swapfile
  sudo chmod 600 /swapfile
  sudo mkswap /swapfile
  sudo swapon /swapfile
  grep -q /swapfile /etc/fstab || echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
fi

echo "== 7/8 install Hermes for arm64 (fresh toolchain) =="
if [ ! -x "$HOME/.hermes/hermes-agent/.hermes/bin/hermes" ]; then
  curl -fsSL https://hermesagent.com/install.sh | bash
fi
"$HOME/.hermes/hermes-agent/.hermes/bin/hermes" --version || fail "hermes CLI broken after install"

echo "== 8/8 gateway =="
mkdir -p "$HOME/.config/systemd/user/default.target.wants"
systemctl --user daemon-reload || true
systemctl --user enable hermes-gateway.service || true
systemctl --user restart hermes-gateway.service
sleep 8
systemctl --user --no-pager --full status hermes-gateway.service | head -12
echo
echo "DONE. Gateway should be up (check Discord)."
echo "Follow-ups: (1) keep old t3.micro STOPPED as fallback for ~2 weeks, then terminate + delete its volume in console;"
echo "(2) npm install inside ~/personal-site-app when you next build; (3) new box = new public IP."
