# What this config manages

A map, not a copy: what is managed and where. The values, and why each was
chosen, are in comments next to them in the file named. Change a value there;
this page only changes when something new is managed.

## Where each setting lives

```
kadir-macbook
├── System: name, user, Determinate Nix, sudo with Touch ID ........ darwin.nix
├── System Settings ................................................ darwin.nix
│   ├── Appearance: dark mode, lock screen picture
│   ├── Menu bar and Control Center: auto-hide, clock, shown/hidden items
│   │   (shown/hidden items and the lock screen clock: home.nix)
│   ├── Desktop & Dock: Dock, widgets, Stage Manager, tiling, Mission
│   │   Control, hot corners, animation speeds
│   ├── Battery and sleep timers, Lock Screen password delay
│   ├── Keyboard: key repeat, text corrections, window shortcuts off
│   ├── Trackpad: gestures (3 fingers belong to OmniWM), click, speed
│   ├── Screenshots: to the clipboard
│   ├── Privacy: analytics and Apple ads off
│   ├── Firewall, Guest User, Software Update
│   └── Display, keyboard backlight, Night Shift, charge limit,
│       Continuity Camera, Finder sidebar ...................... tools/mac-settings.m
├── Finder: view, extensions, sidebar, snap to grid, desktop icons .. darwin.nix
├── Default apps: Ghostty (scripts), Zen (web, set once) ............ darwin.nix
├── Apps
│   ├── Homebrew casks (all GUI apps; never upgraded by a switch) .... darwin.nix
│   ├── OmniWM (cask), started at login ............................. darwin.nix
│   │   └── its settings ...................................... omniwm/*.luau
│   ├── Orca (cask from its tap: flake.nix): telemetry off, UI zoom 110%, UI font . darwin.nix
│   ├── Zen (app: cask): extensions and their settings, policies, prefs,
│   │   containers, spaces, search .................................. home.nix
│   ├── Ghostty, zsh, git, gh, direnv, glow ........................... home.nix
│   └── Desktop picture ............................................... home.nix
├── Website blocking for the whole Mac ................................ blocker/
└── Background jobs
    ├── Nix garbage collection, when the disk runs low (Determinate) . darwin.nix
    ├── Blocker and its daily list download ........................... blocker/
    └── OmniWM at login ............................................. darwin.nix

On GitHub (.github/workflows): build.yml builds every push; update.yml
updates flake.lock daily and commits it only if it builds.
Schedules of every job: README.md, "Everything that runs on its own".
```

Logs: `/var/log/nix-macbook/`, one file per job and day, kept 90 days.
mac-settings runs during `update` (darwin.nix) and prints there.

## Check these after a macOS update

Built-in nix-darwin and home-manager options come first; shell is the
fallback. These are undocumented preference keys, or have no option and are
written by shell code in `postActivation` (darwin.nix, blocker/) or by
`tools/mac-settings.m` through private macOS frameworks. A macOS update can
rename or move them, and nothing fails loudly when it does.

- Menu bar items, Control Gallery suggestions, large lock screen clock
  (ByHost preferences, home.nix `currentHostDefaults`)
- Keyboard shortcuts (symbolic hotkey numbers, darwin.nix
  `CustomUserPreferences`): window shortcuts off for OmniWM, incl. ⌘M
- Finder snap to grid, lock screen picture, analytics switches (incl.
  Orca's managed policy), video streaming on battery, Lock Screen password
  delay
- Display brightness, keyboard backlight, Night Shift, charge limit, display
  resolution, Continuity Camera (mac-settings)
- Website blocking: Mullvad's DNS, blocker jobs turned back on

## Not set by this config

Privacy permissions (microphone, "System & App Protection Override", formerly
Accessibility, which OmniWM and FluidVoice need, and so on), sign-ins, Location
Services, Zen pinned tabs, SSH keys, Docker's memory and
disk limits, Control Center layout, Xcode, DaVinci Resolve. Also: "Allow
notifications from iPhone" and its sounds (protected store), "Share iCloud
Analytics" (stored in your Apple Account), the large clock's font and weight,
and "Show on all Spaces" for the wallpaper (every Space, and the default for new
ones, is already black).
