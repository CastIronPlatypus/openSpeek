#!/usr/bin/env bash
# Pull-based auto-deploy: if origin/main has new commits, fast-forward to them, test, build, swap in the
# new build, restart, health-check, and roll back automatically if anything fails.
# Run by the openspeek-update.timer every few minutes. Safe to run by hand: deploy/auto-update.sh
#
# Test hooks (env): REPO, BRANCH, RESTART_APP_CMD, RESTART_PHONON_CMD, HEALTH_URL (empty = skip), SKIP_TESTS=1
set -euo pipefail

REPO="${REPO:-$(cd "$(dirname "$0")/.." && pwd)}"
BRANCH="${BRANCH:-main}"
RESTART_APP_CMD="${RESTART_APP_CMD:-systemctl --user restart openspeek}"
RESTART_PHONON_CMD="${RESTART_PHONON_CMD:-systemctl --user restart phonon}"
HEALTH_URL="${HEALTH_URL-http://127.0.0.1:8787/api/health}"
USER_UNITS="${USER_UNITS:-$HOME/.config/systemd/user}"

log() { echo "[auto-update] $*"; }

cd "$REPO"
exec 9>"$REPO/.git/auto-update.lock"
flock -n 9 || { log "another update is running"; exit 0; }

git fetch --quiet origin "$BRANCH"
local_sha=$(git rev-parse HEAD)
remote_sha=$(git rev-parse "origin/$BRANCH")

if [ "$local_sha" = "$remote_sha" ] || git merge-base --is-ancestor "$remote_sha" "$local_sha"; then
  log "up to date ($(git rev-parse --short HEAD))"
  exit 0
fi
if ! git merge-base --is-ancestor "$local_sha" "$remote_sha"; then
  log "ERROR: local and origin/$BRANCH have diverged; not updating. Push or reset by hand."
  exit 1
fi
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  log "ERROR: uncommitted changes in $REPO; not updating."
  exit 1
fi

failed_file="$REPO/.git/auto-update.failed"
if [ -f "$failed_file" ] && [ "$(cat "$failed_file")" = "$remote_sha" ]; then
  log "origin/$BRANCH ($(git rev-parse --short "$remote_sha")) already failed to deploy; waiting for a new commit"
  exit 0
fi

prev="$local_sha"
restarted_app=0
restarted_phonon=0
log "updating $(git rev-parse --short "$prev") -> $(git rev-parse --short "$remote_sha")"
changed=$(git diff --name-only "$prev" "$remote_sha")
git merge --ff-only --quiet "origin/$BRANCH"

rollback() {
  log "FAILED: $1. Rolling back to $(git rev-parse --short "$prev")."
  echo "$remote_sha" > "$failed_file"
  git reset --hard --quiet "$prev"
  if [ -d dist.old ]; then rm -rf dist; mv dist.old dist; fi
  rm -rf dist.new
  if echo "$changed" | grep -q 'package-lock.json'; then
    npm ci --no-audit --no-fund >/dev/null 2>&1 || true
    (cd server && npm ci --omit=dev --no-audit --no-fund >/dev/null 2>&1) || true
  fi
  # Re-restart whatever the failed update had restarted, so it runs the old code again.
  if [ "$restarted_phonon" = 1 ]; then $RESTART_PHONON_CMD || true; fi
  if [ "$restarted_app" = 1 ]; then $RESTART_APP_CMD || true; fi
  exit 1
}

echo "$changed" | grep -qx 'package-lock.json' && { npm ci --no-audit --no-fund || rollback "npm ci"; }
echo "$changed" | grep -qx 'server/package-lock.json' && { (cd server && npm ci --omit=dev --no-audit --no-fund) || rollback "server npm ci"; }

npm run typecheck >/dev/null || rollback "typecheck"
if [ "${SKIP_TESTS:-0}" != 1 ]; then npm run test:all >/dev/null 2>&1 || rollback "tests"; fi
rm -rf dist.new
npx vite build --outDir dist.new --emptyOutDir >/dev/null || rollback "build"

# Install changed service files, if any.
if echo "$changed" | grep -qE '^deploy/.*\.(service|timer)$'; then
  cp deploy/openspeek*.service deploy/openspeek*.timer deploy/phonon.service "$USER_UNITS"/ 2>/dev/null || true
  systemctl --user daemon-reload 2>/dev/null || true
fi

rm -rf dist.old
[ -d dist ] && mv dist dist.old
mv dist.new dist

# Restart only what the change needs. The app serves dist/ from disk on every request, so a client-only
# change needs no restart. Phonon is a separate program that never depends on this repo's code.
need_app=0; need_phonon=0
echo "$changed" | grep -qE '^(server/|deploy/openspeek\.service$)' && need_app=1
echo "$changed" | grep -qx 'deploy/phonon.service' && need_phonon=1
if [ "$need_phonon" = 1 ]; then restarted_phonon=1; $RESTART_PHONON_CMD || rollback "phonon restart"; fi
if [ "$need_app" = 1 ]; then restarted_app=1; $RESTART_APP_CMD || rollback "app restart"; fi
log "restarted: app=$need_app phonon=$need_phonon (client-only changes need neither)"

if [ -n "$HEALTH_URL" ]; then
  ok=0
  for _ in $(seq 1 20); do
    if curl -fsS -m 5 "$HEALTH_URL" >/dev/null 2>&1; then ok=1; break; fi
    sleep 3
  done
  [ "$ok" = 1 ] || rollback "health check after restart"
fi

rm -rf dist.old
log "now running $(git rev-parse --short HEAD): $(git log -1 --format=%s)"
