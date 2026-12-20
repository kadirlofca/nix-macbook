# User guide

How this Mac behaves day to day. Setup is in [README.md](README.md).

## Updates
- GitHub updates `flake.lock` every day at 13:00 New York time (14:00 in
  summer), only if the new
  versions build. At 19:00 (or on wake) the Mac pulls and applies it. `update`
  does the Mac's part right now. Everything scheduled: README.md, "Everything
  that runs on its own".
- If GitHub's update fails, you get an email and the Mac stays on the last good
  versions.
- If the 19:00 update fails, an alert stays on screen; after any failed update every new terminal shows a red line
  until the next update succeeds.
- A daily run that hangs is stopped after 3 hours and counts as failed.
- What each update and cleanup did: `/var/log/nix-macbook/`, one log per job
  and day (`update-2026-12-20.log`, `cleanup-2026-12-20.log`). Runs at a glance:
  `grep -h === /var/log/nix-macbook/*.log`
- Updates are skipped while the repo has uncommitted changes. Commit or stash.
- `update` applies commits you have not pushed yet; the 19:00 run doesn't, and alerts until they're pushed.

## Changing things
- Edit the `.nix` files, commit, then run `update`. Or, without committing:
  `sudo darwin-rebuild switch --flake ~/Projects/nix-macbook#kadir-macbook`
- New files are invisible to Nix until you `git add` them.
- Blocked sites: `blocker/blocked-domains.txt`; allowed: `blocker/allowed-domains.txt`.
- A Wi-Fi login page that won't load: `sudo dns-portal`.
- Don't edit `flake.lock` by hand; GitHub keeps it current.
- Apps: add the cask to `homebrew.casks` in `darwin.nix`. Anything installed
  with `brew install` is removed at the next apply (its data is kept).
- Every apply also upgrades Homebrew apps that do not update themselves.
- Close Zen before applying, or changes to its spaces are skipped (applied at the next apply with Zen closed).

## Undoing
- `sudo darwin-rebuild --rollback` goes back one version. Only the last 3 are
  kept, Homebrew apps are not rolled back, and the next update moves forward again.
- Every version of `flake.lock` that ever ran is in git history.
- `darwin-version --configuration-revision` shows the commit the running system was built from.

## Where things are
- Repo: always `~/Projects/nix-macbook`. If it is missing, the updater clones it.
- Cleanup: Sundays at 03:00 (old versions, caches).
- Git fetches GitHub over HTTPS and pushes over SSH.
- Zen is set as the default browser once, on the first setup (macOS asks you to
  confirm). After that the config leaves your choice alone.
- Mullvad VPN: its DNS is the website blocker, so blocked sites stay blocked
  while connected. Its own ad/tracker blocking switches have no effect.
- Ghostty opens `.command`/`.tool` scripts and executables, as Terminal did.
  Apps with their own "open terminal" setting must be pointed at it by hand.

## Not managed
Privacy permissions, sign-ins, Zen pinned tabs, SSH keys,
Docker's memory and disk limits,
Control Center layout, Xcode, DaVinci Resolve.

Display auto-brightness, keyboard backlight, Night Shift, the 85% charge limit, display resolution,
Continuity Camera and the Finder sidebar favorite are re-applied at every login, and when an update
changes mac-settings (often after a compiler update in nixpkgs). Changes made in System Settings last
until then. OmniWM is restarted by an update that changes it, even if you had quit it.
