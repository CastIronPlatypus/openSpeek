# Agent instructions for openSpeek

## GitHub account for this repo
- The repo is `CastIronPlatypus/openSpeek`. The default `gh` account on this machine is **`IKnowAboutThat`**, and it has read-only access here (pushes fail with 403).
- For **any** `gh` or git operation that needs write access or talks to GitHub as the owner (push, PRs, releases, issues), first switch accounts:
  `gh auth switch --user CastIronPlatypus`
- **Always switch back when you are done, even if the operation failed**, so the default is never left switched:
  `gh auth switch --user IKnowAboutThat`
- Confirm with `gh auth status` that `IKnowAboutThat` is active before you finish.
- Do not run `gh auth login` or change credentials yourself; Whitney signs in.
- The auto-update timer (`deploy/auto-update.sh`) only fetches this public repo, so it works under either account.

## Deployment
Runs on `ares` at `https://ares.tail2a835b.ts.net/openspeek/`. See `deploy/RUNBOOK.md`. After pushing to `main`, the host picks the change up within about 5 minutes, tests it, deploys it, and rolls back on failure.
