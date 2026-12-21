#!/bin/sh
# Rebuild/redeploy openSpeek on this machine. See deploy/RUNBOOK.md.
set -e
cd "$(dirname "$0")/.."
npm ci --no-audit --no-fund
(cd server && npm ci --omit=dev --no-audit --no-fund)
npm run build
[ -x ~/.local/bin/ptts-openai-server ] || deploy/build-phonon-server.sh
mkdir -p ~/.config/systemd/user
cp deploy/openspeek*.service deploy/openspeek*.timer deploy/phonon.service ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now phonon.service openspeek.service openspeek-health.timer openspeek-update.timer
systemctl --user restart openspeek
sudo loginctl enable-linger "$USER"
tailscale serve --bg --https=443 --set-path=/openspeek http://127.0.0.1:8787
