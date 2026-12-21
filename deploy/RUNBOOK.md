# openSpeek deployment runbook (host `ares`, https://ares.tail2a835b.ts.net/openspeek/)

- App: user systemd unit `openspeek` (Node, 127.0.0.1:8787, Restart=always). Starts at boot via user linger.
- Health: timer `openspeek-health` hits /api/health every minute and restarts the app on failure.
- HTTPS: `tailscale serve --set-path=/openspeek` (prefix stripped before the app; config persists in tailscaled, enabled at boot). Tailnet only. Nothing is served at `/`. The client uses relative `./api/...` URLs so it works under the prefix.
- Speech: in-browser Phonon, Edge TTS, and server-side Phonon via `phonon` (user unit; Phonon's native `ptts-openai-server` on 127.0.0.1:8880, model kept loaded, ~210 MB RAM, no Docker; Docker is disabled on this host). `deploy/build-phonon-server.sh` compiles it (~10-20 min).
- Feedback is stored in `.feedback/` (gitignored? add it if needed).

Redeploy after `git pull`: `deploy/install.sh`
Status: `systemctl --user status openspeek openspeek-health.timer; tailscale serve status`
Logs: `journalctl --user -u openspeek -u phonon -f`

## Auto-update
`openspeek-update.timer` runs `deploy/auto-update.sh` every 5 minutes (and 3 min after boot). If `origin/main` has new commits it fast-forwards, runs typecheck + all tests, builds into `dist.new`, swaps it in, restarts only what the change needs (nothing for client-only changes, since the app reads `dist/` from disk on every request; `openspeek` for `server/` or its unit file; `phonon` only if `deploy/phonon.service` changed), and checks `/api/health`. Any failure rolls back to the previous commit and build, and that commit is not retried until a newer one is pushed. It refuses to run if the checkout has uncommitted changes or has diverged from origin (e.g. unpushed local commits plus new remote ones). Pull-based because the host is tailnet-only, so GitHub can't call it.
Logs: `journalctl --user -u openspeek-update`. Run now: `systemctl --user start openspeek-update`.
It does not rebuild the Phonon server binary; re-run `deploy/build-phonon-server.sh` by hand for that.
