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
2. **The Mac, daily from 19:00** (or on wake): pulls the repo, builds it and
   switches to it. It never resolves versions itself, so it only gets versions
   that built. Changes that loosen website blocking wait 1 hour first (below).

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

## Everything that runs on its own

| What | When | Does | Log | Defined in |
|---|---|---|---|---|
| Input update (GitHub) | daily 13:00 New York (14:00 summer) | updates `flake.lock`, builds it, commits only if it built | GitHub Actions; failures emailed | `.github/workflows/update.yml` |
| Build check (GitHub) | every push and pull request (not docs-only) | builds the whole system | GitHub Actions | `.github/workflows/build.yml` |
| Mac update (`auto-update`) | wakes hourly; a full run from 19:00 once the last success is 20 h old, any time once it is 24 h old, and hourly while a blocking change is held | pulls, builds, cool-down check, switches, keeps 3 generations; restarts the guardian if it was stopped | `update-DATE.log` (only full runs) | `updater.nix` |
| Cleanup (`nix-gc`) | Sunday 03:00 (waits up to 1 h for an update) | old generations, unused store paths, duplicate files, Homebrew cache | `cleanup-DATE.log` | `updater.nix` |
| Blocker (`dnscrypt-proxy`) | always, restarted if it stops | answers every DNS lookup | `dnscrypt-proxy.log` | `blocker/` |
| Guardian (`dns-guardian`) | every minute, at boot, and at once when network settings change | puts DNS, blocker jobs, firewall rule and Mullvad's DNS back | `dns-blocker-DATE.log` (only when it fixes something) | `blocker/` |
| Block lists (`dns-blocker-lists`) | daily 12:00, at boot, at every update | downloads the lists (keeps the last copy if one fails), reloads the blocker | `dns-blocker-DATE.log` (failures) | `blocker/` |
| mac-settings | at login, and when an update changes its values | display, keyboard backlight, Night Shift, charge limit, Finder favorite, resolution, Continuity Camera | `/tmp/mac-settings.log` | `darwin.nix`, `tools/mac-settings.m` |
| OmniWM | at login; restarted if it crashes | window manager | | `darwin.nix` |
| FluidVoice | at login (its own setting, set by the config) | dictation, no window | | `darwin.nix` |

Missed times (Mac asleep) run on wake. Logs are in `/var/log/nix-macbook/`
(except mac-settings), one file per job and day, kept 90 days. Each update
also re-applies every setting, so changes made by hand in System Settings to
something this config manages are undone by the next update.

State the jobs keep, for troubleshooting:

| File | Meaning |
|---|---|
| `/var/db/auto-update.last-success` | time of the last successful update |
| `/var/db/nix-macbook-update.failed` | last update failed (red line in terminals) |
| `/var/db/nix-macbook-update.held` | blocking change held, and until when (yellow line) |
| `/var/db/dns-blocker/hold` | the held change and when it was first seen |
| `/var/lib/dns-blocker/` | downloaded lists and the joined block list |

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
  Zen's own DNS over HTTPS is off and locked.
- **Mullvad VPN** (installed by the config): its DNS is set to the blocker, so
  blocking stays on while connected. Mullvad's own DNS content blocking is off
  as a result; the blocker does that job. Don't change its DNS setting; the
  guardian sets it back.
- **Cool-down**: the update job applies anything that loosens blocking only
  after it has seen the same change for 1 hour: removing a list or domain,
  allowing a domain, shortening the cool-down, or changing `blocker/default.nix`,
  `updater.nix` or the blocker's jobs (also from `darwin.nix`). Only the
  loosening waits: everything else in the update, and any tightening in the
  same edit (added lists or domains), applies at once, built against the
  blocker that is running. New terminals show a yellow line until when. While a
  change is held, the job checks hourly, so it applies within the hour after
  the cool-down. Exception: a blocker override made outside `blocker/` (e.g. in
  `darwin.nix`) can't be separated, so the whole update waits with it.

**Hotel or café Wi-Fi with a login page**: `sudo dns-portal`. It only works
while the internet doesn't, and lasts until you're online or 5 minutes.

**Break glass** (the blocker itself is broken and you're offline): stop the
guardian and use the network's DNS until the next update or restart:

```sh
sudo launchctl bootout system/org.nixos.dns-guardian
sudo networksetup -setdnsservers Wi-Fi Empty
```

(Applying with `sudo darwin-rebuild switch` directly, or going back with
`sudo darwin-rebuild --rollback`, skips the cool-down, so don't use them for
everyday changes.)

## Not managed

Privacy permissions, account sign-ins (App Store, Zen, iCloud), LeechBlock block
lists, Zen pinned tabs, SSH keys, Docker's resource limits,
the Control Center layout, Xcode, and DaVinci Resolve (no Homebrew cask).
