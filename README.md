# nix-macbook

Reproducible macOS setup for an Apple Silicon MacBook: nix-darwin, home-manager
and nix-homebrew on Determinate Nix.

> **Status: the config builds** (GitHub Actions, macOS runner, every change and
> daily). `bootstrap.sh` and activation have not been run on a fresh Mac yet.

## Fresh Mac

Follow [FRESH-MAC.md](FRESH-MAC.md), a checklist from Setup Assistant to
signed-in accounts. In short: create the account with the short name
`kadirlofca` in Setup Assistant, then run:

```sh
curl -fsSL https://raw.githubusercontent.com/kadirlofca/nix-macbook/main/bootstrap.sh | bash
```

It installs the Xcode command line tools and Determinate Nix, clones this repo
to `~/Projects/nix-macbook` (the only location `update` uses), and runs the
first `darwin-rebuild switch`. The manual steps after it (permissions, mail
and other accounts, SSH key) are in the checklist.

## How updates work

1. **GitHub, daily at 13:00 New York time (14:00 in summer)** (`.github/workflows/update.yml`):
   updates every input to its newest version, builds the whole system on a Mac
   runner, and commits the new `flake.lock` only if the build succeeds.
2. **The Mac, when you run `update`**: pulls the repo and switches to it.
   It never resolves versions itself, so it only gets versions that built.
   Nothing switches the Mac in the background. A new terminal reminds you
   when the last switch is 7 or more days old, or when macOS has updated
   since then.

Every push is also built by `.github/workflows/build.yml`. Both run free on
GitHub's standard runners because the repo is public.

A failed `update` prints its error in the terminal and leaves the Mac on the
version it was on. Each `update` also deletes rollback points older than 30
days; Determinate Nix frees their disk space when the disk runs low (or now:
`sudo nix-collect-garbage`). A failed GitHub update is emailed to you, and the
Mac stays on the last good versions.

```sh
update   # git pull --ff-only, then sudo darwin-rebuild switch
```

To apply your own edits: commit them, then run `update` (it applies local
commits too).

GUI apps all come from Homebrew casks. A switch installs missing casks and
removes ones no longer listed, but never upgrades an installed app: apps that
update themselves do so, and the two that don't (Blender, Yubico
Authenticator) are upgraded with `brew upgrade --cask <name>`.

Day-to-day details and gotchas: [USER-GUIDE.md](USER-GUIDE.md).

## Everything that runs on its own

| What | When | Does | Log | Defined in |
|---|---|---|---|---|
| Input update (GitHub) | daily 13:00 New York (14:00 summer) | updates `flake.lock`, builds it, commits only if it built | GitHub Actions; failures emailed | `.github/workflows/update.yml` |
| Build check (GitHub) | every push and pull request (not docs-only) | builds the whole system | GitHub Actions | `.github/workflows/build.yml` |
| Nix garbage collection (Determinate) | when the disk runs low | frees store paths nothing uses | | `darwin.nix` (`determinateNix`) |
| Blocker (`dnscrypt-proxy`) | always, restarted if it stops | answers every DNS lookup | `dnscrypt-proxy.log` | `blocker/` |
| Guardian (`dns-guardian`) | every minute, at boot, and at once when network settings change | puts DNS, the firewall rule and Mullvad's DNS back | `dns-blocker-DATE.log` (only when it fixes something) | `blocker/` |
| Block lists (`dns-blocker-lists`) | daily 12:00 and at boot; every update re-joins your own lists | downloads the lists (keeps the last copy if one fails), reloads the blocker | `dns-blocker-DATE.log` (failures) | `blocker/` |
| OmniWM | at login (launchd agent `omniwm`) | window manager | | `darwin.nix` |
| FluidVoice | at login (its own setting, set by the config) | dictation, no window | | `darwin.nix` |

Missed times (Mac asleep) run on wake. Logs are in `/var/log/nix-macbook/`,
one file per job and day, kept 90 days.

**`update` puts the Mac back to the config.** Every update re-applies every
setting the config manages, including the ones `tools/mac-settings.m` sets
and Zen as the default browser (macOS asks you to confirm that one, only when
something else had become the default), and turns the blocker's jobs back on.
Changes made by hand in System Settings to something the config manages last
until the next `update`. Nothing else reverts them on a schedule; the
blocker's guardian is the one exception, by design.

State the jobs keep, for troubleshooting:

| File | Meaning |
|---|---|
| `/var/lib/dns-blocker/` | downloaded lists and the joined block list |

## Layout

| File | Owns |
|---|---|
| `flake.nix` | Inputs, the shared `user`/`host` values, host definition, Homebrew taps |
| `flake.lock` | The exact version of every input; updated by GitHub, not by hand |
| `darwin.nix` | System settings (Dock, Finder, menu bar, sleep), Homebrew casks, default terminal (Ghostty) |
| `blocker/` | Website blocking for the whole Mac: lists, your own blocked and allowed domains |
| `home.nix` | Git, gh, zsh (suggestions, completion, highlighting), direnv, Ghostty, glow, opencode, OmniWM settings, wallpaper, Zen settings (the app is a cask), per-Mac menu bar items |
| `bootstrap.sh` | One-command setup for a fresh Mac |
| `FRESH-MAC.md` | Checklist for a fresh Mac, including the manual steps |
| `SETTINGS.md` | Map of what is managed where, and what to check after a macOS update |
| `omniwm/settings.luau` | OmniWM window manager settings (edit here, not in OmniWM's Settings window) |
| `glow/reading.json` | glow's reading style: colours and spacing for Markdown in the terminal |
| `tools/mac-settings.m` | Auto-brightness, keyboard backlight, Night Shift, charge limit and the Finder sidebar favorite (settings with no preferences file) |
| `.github/workflows/` | Daily input update (`update.yml`) and build check (`build.yml`: lint, then build) |
| `statix.toml` | Lint rules turned off (see the lint check in `flake.nix`; `nix fmt` formats) |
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

Change them like any other setting: edit, commit, `update`. There is no
on/off switch; what keeps it on:

- **Guardian** (every minute, and at once when network settings change): sets
  every network service's DNS back to `127.0.0.1`, re-enables the firewall
  rule and Mullvad's DNS setting. Logged to
  `/var/log/nix-macbook/dns-blocker-DATE.log`.
- **`update`**: turns every blocker job back on, whether it was stopped,
  disabled, or its job file edited or removed, and runs the guardian. A
  stopped job also comes back at the next restart.
- **Firewall (pf)**: DNS sent anywhere but this Mac (ports 53, 853, 8853) is
  dropped, except from the blocker itself, so apps can't ask another server.
  Zen's own DNS over HTTPS is off and locked.
- **Mullvad VPN** (installed by the config): its DNS is set to the blocker, so
  blocking stays on while connected. Mullvad's own DNS content blocking is off
  as a result; the blocker does that job. Don't change its DNS setting; the
  guardian sets it back.

**Hotel or café Wi-Fi with a login page**: `sudo dns-portal`. It only works
while the internet doesn't, and lasts until you're online or 5 minutes.

**Break glass** (the blocker itself is broken and you're offline): stop the
guardian, remove the firewall rule and use the network's DNS until the next
update or restart (both put everything back):

```sh
sudo launchctl bootout system/org.nixos.dns-guardian
sudo pfctl -a com.apple/250.dns-blocker -F rules
sudo networksetup -setdnsservers Wi-Fi Empty   # and any other service in use
sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder
```

With Mullvad connected, also `mullvad dns set default`.

## Not managed

Privacy permissions, account sign-ins (App Store, Zen, iCloud), Zen pinned tabs, SSH keys, Docker's resource limits,
the Control Center layout, Xcode, and DaVinci Resolve (no Homebrew cask).
