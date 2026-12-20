# User guide

How this Mac behaves day to day. Setup is in [README.md](README.md).

## Updates
- GitHub updates `flake.lock` every day at 13:00 New York time (14:00 in
  summer), only if the new
  versions build. From 19:00 (or on wake) the Mac pulls and applies it. `update`
  does the Mac's part right now. Everything scheduled: README.md, "Everything
  that runs on its own".
- If GitHub's update fails, you get an email and the Mac stays on the last good
  versions.
- If it fails, an alert stays on screen and every new terminal shows a red line
  until the next update succeeds.
- What each update and cleanup did: `/var/log/nix-macbook/`, one log per job
  and day (`update-2026-12-20.log`, `cleanup-2026-12-20.log`). Runs at a glance:
  `grep -h === /var/log/nix-macbook/*.log`
- Updates are skipped while the repo has uncommitted changes. Commit or stash.
- Commits you have not pushed yet are applied too.
- A change that loosens website blocking (README.md, "Website blocking") waits
  1 hour; the rest of the update applies at once. New terminals show a yellow
  line until when.

## Changing things
- Edit the `.nix` files, commit, then run `update`. (`sudo darwin-rebuild switch
  --flake ~/Projects/nix-macbook#kadir-macbook` applies uncommitted edits, but
  skips the website blocking cool-down.)
- New files are invisible to Nix until you `git add` them.
- Blocked sites: `blocker/blocked-domains.txt`. Unblocking waits 1 hour.
- A Wi-Fi login page that won't load: `sudo dns-portal`.
- Don't edit `flake.lock` by hand; GitHub keeps it current.
- Apps: add the cask to `homebrew.casks` in `darwin.nix`. Anything installed
  with `brew install` is removed at the next apply (its data is kept).
- Every apply also upgrades Homebrew apps that do not update themselves.
- Close Zen before applying, or its containers and spaces are skipped.

## Undoing
- `sudo darwin-rebuild --rollback` goes back one version. Only the last 3 are
  kept, Homebrew apps are not rolled back, the next update moves forward again,
  and it skips the website blocking cool-down.
- Every version of `flake.lock` that ever ran is in git history.
- `darwin-version` shows the commit the running system was built from.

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
Privacy permissions, sign-ins, LeechBlock block lists, Zen pinned tabs, SSH keys,
Docker's memory and disk limits,
Control Center layout, Xcode, DaVinci Resolve.

Display auto-brightness, keyboard backlight, Night Shift and the 85% charge limit are re-applied at every
login, so changes made in System Settings last until the next login.
