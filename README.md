# nix-macbook

Reproducible macOS setup for an Apple Silicon MacBook: nix-darwin, home-manager
and nix-homebrew on Determinate Nix.

> **Status: the config builds** (GitHub Actions, macOS runner, every change and
> daily). `bootstrap.sh` and activation have not been run on a fresh Mac yet.

## Fresh Mac

Create the account with the short name `kadirlofca` in Setup Assistant, then run:

```sh
curl -fsSL https://raw.githubusercontent.com/kadirlofca/nix-macbook/main/bootstrap.sh | bash
```

It installs the Xcode command line tools and Determinate Nix, clones this repo
to `~/Projects/nix-macbook` (the only location the updater uses), and runs the
first `darwin-rebuild switch`. Its closing message lists the few manual steps.

## How updates work

1. **GitHub, daily at 13:00 New York time (14:00 in summer)** (`.github/workflows/update.yml`):
   updates every input to its newest version, builds the whole system on a Mac
   runner, and commits the new `flake.lock` only if the build succeeds.
2. **The Mac, daily at 19:00** (or on wake): pulls the repo and switches to it.
   It never resolves versions itself, so it only gets versions that built.
   Changes that loosen website blocking wait 1 hour first (below).

Every push is also built by `.github/workflows/build.yml`. Both run free on
GitHub's standard runners because the repo is public.

A failed Mac update shows an alert and a red line in every new terminal until the
next success. Every update (daily, manual, skipped or failed) and cleanup is
logged in `/var/log/nix-macbook/`, one file per job and day, e.g.
`update-2026-12-20.log`: commits applied, Nix package and Homebrew changes,
errors. Each run starts with a `===` line. Kept 90 days. A failed GitHub update is emailed
to you, and the Mac stays on the last good versions.

```sh
update   # run the Mac's update right now: sudo nix-macbook-update --now
```

To apply your own edits: commit them (pushing is optional; local commits are
applied too), then run `update`.

Day-to-day details and gotchas: [USER-GUIDE.md](USER-GUIDE.md).

## Layout

| File | Owns |
|---|---|
| `flake.nix` | Inputs, the shared `user`/`host`/`repoUrl` values, host definition, Homebrew taps |
| `flake.lock` | The exact version of every input; updated by GitHub, not by hand |
| `darwin.nix` | System settings (Dock, Finder, menu bar, sleep), Homebrew casks, default terminal (Ghostty) |
| `updater.nix` | The Mac's update job (with the blocking cool-down) and the weekly cleanup |
| `blocker/` | Website blocking for the whole Mac: lists, your own blocked and allowed domains, cool-down |
| `home.nix` | Git, zsh (suggestions, completion, highlighting), direnv, wallpaper, Zen browser |
| `bootstrap.sh` | One-command setup for a fresh Mac |
| `SETTINGS.md` | Map of what is managed where, and what to check after a macOS update |
| `omniwm/settings.luau` | OmniWM window manager settings (edit here, not in OmniWM's Settings window) |
| `glow/reading.json` | glow's reading style: colours and spacing for Markdown in the terminal |
| `tools/mac-settings.m` | Auto-brightness, keyboard backlight, Night Shift, charge limit and the Finder sidebar favorite (settings with no preferences file) |
| `.github/workflows/` | Daily input update (`update.yml`) and build check (`build.yml`) |
| `USER-GUIDE.md` | Day-to-day behaviour and gotchas |

## Website blocking

Every app's DNS goes through dnscrypt-proxy on this Mac (`blocker/`), which
blocks ads, trackers, malware, social media, adult sites, gambling, Apple
telemetry, other DNS/VPN/proxy services (Mullvad allowed), and your own list:
YouTube, Discord, Twitch, Kick. The rest is sent encrypted to public resolvers
that keep no logs. The lists download daily at 12:00 (HaGeZi, ~740,000 domains).

| File | |
|---|---|
| `blocker/blocklists.txt` | Downloaded lists |
| `blocker/blocked-domains.txt` | Your own blocked domains (each covers its subdomains) |
| `blocker/allowed-domains.txt` | Never blocked |
| `blocker/cooldown-hours` | 1 (hours) |

It is meant to be hard to switch off on a whim:

- **Guardian** (every minute, and at once when network settings change): sets
  every network service's DNS back to `127.0.0.1`, restarts stopped or edited
  blocker jobs, re-enables the firewall rule. Logged to
  `/var/log/nix-macbook/dns-blocker-DATE.log`.
- **Firewall (pf)**: DNS sent anywhere but this Mac (ports 53, 853, 8853) is
  dropped, except from the blocker itself, so apps can't ask another server.
  Zen's own DNS over HTTPS is off and locked. Mullvad, if installed, is pointed
  at the blocker.
- **Cool-down**: the update job applies anything that loosens blocking only
  after it has seen the same change for 1 hour: removing a list or domain,
  allowing a domain, shortening the cool-down, or changing `blocker/`,
  `updater.nix`, `flake.nix` or the blocker's jobs (also from `darwin.nix`).
  The whole update waits with it; new terminals show a yellow line until when.
  Adding lists or domains applies at the next update. While a change is held,
  the job checks hourly, so it applies within the hour after the cool-down.

**Hotel or café Wi-Fi with a login page**: `sudo dns-portal`. It only works
while the internet doesn't, and lasts until you're online or 5 minutes.

**Break glass** (the blocker itself is broken and you're offline): stop the
guardian and use the network's DNS until the next update or restart:

```sh
sudo launchctl bootout system/org.nixos.dns-guardian
sudo networksetup -setdnsservers Wi-Fi Empty
```

(Applying with `sudo darwin-rebuild switch` directly skips the cool-down, so
don't use it for everyday changes.)

## Not managed

Privacy permissions, account sign-ins (App Store, Zen, iCloud), LeechBlock block
lists, Zen pinned tabs, SSH keys, Docker's resource limits,
the Control Center layout, Xcode, and DaVinci Resolve (no Homebrew cask).
