# User guide

How this Mac behaves day to day. Setup is in [README.md](README.md).

## Updates
- GitHub updates `flake.lock` every day at 13:00 New York time (14:00 in
  summer), only if the new versions build. The Mac applies it only when you run
  `update` (`git pull --ff-only`, then `sudo darwin-rebuild switch`). Nothing
  switches the Mac in the background. Everything scheduled: README.md,
  "Everything that runs on its own".
- A new terminal shows a yellow reminder when the last `update` is 7 or more
  days old, or when macOS has updated since then. Run `update` after a macOS
  update, so anything it broke shows up while you're at the Mac.
- If GitHub's update fails, you get an email and the Mac stays on the last good
  versions.
- A failed `update` prints its error and leaves the Mac on the version it was on.
- `update` applies commits you have not pushed yet.

## Changing things
- Edit the `.nix` files, commit, then run `update`. Or, without committing:
  `sudo darwin-rebuild switch --flake ~/Projects/nix-macbook#kadir-macbook`
- New files are invisible to Nix until you `git add` them.
- Blocked sites: `blocker/blocked-domains.txt`; allowed: `blocker/allowed-domains.txt`.
- A Wi-Fi login page that won't load: `sudo dns-portal`.
- Don't edit `flake.lock` by hand; GitHub keeps it current.
- Apps: add the cask to `homebrew.casks` in `darwin.nix`. Anything installed
  with `brew install` is removed at the next apply (its data is kept).
- An apply never upgrades an installed app. Apps update themselves, except
  Blender and Yubico Authenticator: `brew upgrade --cask blender
  yubico-authenticator` (marked "no self-update" in `darwin.nix`).
- Close Zen before applying, or changes to its spaces are skipped (applied at the next apply with Zen closed).

## Undoing
- `sudo darwin-rebuild --rollback` goes back one version. Versions from the
  last 30 days are kept (each `update` deletes older ones; the current one is
  always kept). Homebrew apps are not rolled back, and the next update moves
  forward again.
- Every version of `flake.lock` that ever ran is in git history.
- `darwin-version --configuration-revision` shows the commit the running system was built from.

## Where things are
- Repo: always `~/Projects/nix-macbook` (`update` and the config expect it there).
- Disk space: Determinate Nix frees unused store paths when the disk runs low;
  `sudo nix-collect-garbage` does it now.
- Git fetches GitHub over HTTPS and pushes over SSH.
- Zen is the default browser. If another browser has become the default,
  the next `update` sets Zen back; macOS asks you to confirm.
- Mullvad VPN: its DNS is the website blocker, so blocked sites stay blocked
  while connected. Its own ad/tracker blocking switches have no effect.
- Ghostty opens `.command`/`.tool` scripts and executables, as Terminal did.
  Apps with their own "open terminal" setting must be pointed at it by hand.

## Not managed
Privacy permissions, sign-ins, Zen pinned tabs, SSH keys,
Docker's memory and disk limits,
Control Center layout, Xcode, DaVinci Resolve.

Display auto-brightness, keyboard backlight, Night Shift, the 85% charge limit, display resolution,
Continuity Camera and the Finder sidebar favorite are re-applied at every `update`, like every other
setting. Changes made in System Settings last until then. OmniWM is started at login by the config (leave its own "Start at login" off) and updates itself.
