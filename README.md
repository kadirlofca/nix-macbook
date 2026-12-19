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

To apply your own edits (commit or stash them afterwards, or the nightly update
is skipped):

```sh
sudo darwin-rebuild switch --flake ~/Projects/nix-macbook#kadir-macbook
```

Day-to-day details and gotchas: [USER-GUIDE.md](USER-GUIDE.md).

## Layout

| File | Owns |
|---|---|
| `flake.nix` | Inputs, the shared `user`/`host`/`repoUrl` values, host definition, Homebrew taps |
| `flake.lock` | The exact version of every input; updated by GitHub, not by hand |
| `darwin.nix` | System settings (Dock, Finder, menu bar, sleep), Homebrew casks, default terminal (Ghostty), update and cleanup jobs |
| `home.nix` | Git, zsh (suggestions, completion, highlighting), direnv, wallpaper, Zen browser |
| `bootstrap.sh` | One-command setup for a fresh Mac |
| `SETTINGS.md` | Every setting this config applies, as a tree |
| `omniwm/settings.luau` | OmniWM window manager settings (edit here, not in OmniWM's Settings window) |
| `glow/reading.json` | glow's reading style: colours and spacing for Markdown in the terminal |
| `tools/mac-settings.m` | Auto-brightness, keyboard backlight, Night Shift, charge limit and the Finder sidebar favorite (settings with no preferences file) |
| `.github/workflows/` | Daily input update (`update.yml`) and build check (`build.yml`) |
| `USER-GUIDE.md` | Day-to-day behaviour and gotchas |

## Not managed

Privacy permissions, account sign-ins (App Store, Zen, iCloud), LeechBlock block
lists, Zen pinned tabs, SSH keys, Docker's resource limits,
the Control Center layout, Xcode, and DaVinci Resolve (no Homebrew cask).
