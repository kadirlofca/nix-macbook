# Everything this config sets

A folder-style map of every setting, grouped the way System Settings and the
Mac are organized. The file that sets each group is in brackets. Values that
copy the old Mac are marked *(old Mac)*.

```
kadir-macbook
│
├── System
│   ├── Computer name ........................ kadir-macbook                [darwin.nix]
│   ├── Platform ............................. Apple Silicon (aarch64-darwin)
│   ├── Primary user ......................... kadirlofca
│   ├── Nix .................................. Determinate Nix (nix-darwin leaves it alone)
│   └── sudo ................................. Touch ID
│
├── System Settings
│   │
│   ├── Appearance
│   │   ├── Mode ............................. Dark (never switches automatically)
│   │   ├── Desktop picture .................. solid black                    [home.nix]
│   │   ├── Lock screen picture .............. solid black                    [darwin.nix]
│   │   └── Large clock (Wallpaper → Clock Appearance)  on screen saver and lock screen
│   │                                          (font and weight: set by hand, not in this repo)
│   │
│   ├── Control Center / Menu bar
│   │   ├── Auto-hide menu bar ............... always
│   │   ├── Recent documents, apps, servers .. none
│   │   ├── Suggestions in Control Gallery ... off
│   │   ├── Clock ............................ day of week, date when space allows,
│   │   │                                      12-hour with AM/PM, no seconds, digital
│   │   ├── Shown
│   │   │   ├── Clock
│   │   │   ├── Battery (no percentage)
│   │   │   ├── Control Center
│   │   │   └── Sound (only while in use)
│   │   └── Hidden
│   │       ├── Spotlight
│   │       ├── Siri
│   │       ├── Wi-Fi
│   │       ├── Bluetooth
│   │       ├── AirDrop
│   │       ├── Focus
│   │       ├── Now Playing
│   │       ├── Voice Control
│   │       └── Input menu (keyboard language)
│   │
│   ├── Desktop & Dock
│   │   ├── Dock
│   │   │   ├── Position ..................... right
│   │   │   ├── Auto-hide .................... on, no delay, fast slide (0.15 s)
│   │   │   ├── Size ......................... 73
│   │   │   ├── Magnification ................ off
│   │   │   ├── Minimize effect .............. Genie
│   │   │   ├── Minimize into app icon ....... on
│   │   │   ├── Opening animation ............ off
│   │   │   ├── Open-app dots ................ off
│   │   │   ├── Hidden apps .................. shown translucent
│   │   │   ├── Pinned apps .................. none (only open apps appear)
│   │   │   ├── Downloads stack .............. removed
│   │   │   └── Recent apps .................. off
│   │   ├── Widgets
│   │   │   └── Dim widgets on desktop ....... always
│   │   ├── Windows
│   │   │   ├── Stage Manager ................ off
│   │   │   ├── Click wallpaper to show desktop  off (Stage Manager only)
│   │   │   ├── Drag to screen edge to tile .. on
│   │   │   └── Gaps between tiled windows ... off
│   │   ├── Mission Control
│   │   │   ├── Rearrange Spaces by use ...... on
│   │   │   └── Group windows by app ......... on
│   │   ├── Mission Control animation ........ fast (0.15 s)
│   │   ├── Other animations (faster, kept) .. window sheets/zoom 0.1 s, Quick Look
│   │   │                                      0.15 s, full-screen toolbar 0.15 s
│   │   ├── Hot corners ...................... all off
│   │   ├── Move windows ..................... hold ⌃⌘ and drag anywhere in the window
│   │   └── Default web browser .............. Zen (set once; macOS asks to confirm)
│   │
│   ├── Displays
│   │   ├── Resolution ....................... Default                          [tools/mac-settings.m]
│   │   ├── Automatically adjust brightness .. off      [tools/mac-settings.m]
│   │   └── Night Shift ...................... Sunset to Sunrise, warmth 50%
│   │                                          (needs Location Services)
│   │
│   ├── Battery
│   │   ├── Charge limit ..................... 85%       [tools/mac-settings.m]
│   │   └── Options
│   │       ├── Slightly dim the display on battery ...... off
│   │       └── Optimize video streaming on battery ...... on
│   │
│   ├── Lock Screen / Energy (sleep timers) .. (old Mac)
│   │   ├── On battery ....................... display off after 2 min, Mac sleeps after 1 min
│   │   ├── On power adapter ................. display off after 10 min, Mac sleeps after 1 min
│   │   └── Require password after screen saver or display off ... 1 minute
│   │                                          (set by `update` in a terminal; asks for your password)
│   │
│   ├── Keyboard
│   │   ├── Key repeat rate .................. fast (2)
│   │   ├── Delay until repeat ............... short (15)
│   │   ├── Press and hold for accents ....... off (holding a key repeats it)
│   │   ├── Backlight in low light ........... adjusts automatically  [tools/mac-settings.m]
│   │   ├── Backlight brightness ............. 1/16 (lowest step above off)
│   │   ├── Backlight off after .............. 5 seconds of inactivity
│   │   ├── Shortcuts off .................... F11 show desktop; Globe-⌃ fill, center,
│   │   │                                      halves, Globe-⌃⇧ arrange; ⌘` next window;
│   │   │                                      ⌘M, ⌘H, ⌥⌘H, ⌃⌘F (menu items, all apps)
│   │   └── Text input
│   │       ├── Auto-capitalize .............. off
│   │       ├── Double space for period ...... off
│   │       ├── Auto-correct spelling ........ off
│   │       ├── Smart quotes ................. off
│   │       ├── Smart dashes ................. off
│   │       └── Inline predictions ........... off
│   │
│   ├── Trackpad
│   │   ├── 3-finger swipes .................. off (OmniWM scrolls with 3 fingers)
│   │   ├── 4-finger swipes .................. Spaces / full-screen apps, Mission Control
│   │   ├── Tracking speed ................... 6 of 10
│   │   ├── Click feedback ................... Light
│   │   ├── Tap to click ..................... off
│   │   ├── Secondary click .................. two-finger click
│   │   ├── Three-finger drag ................ off
│   │   └── Natural scrolling ................ on
│   │
│   ├── Screenshots (⇧⌘3 / ⇧⌘4 / ⇧⌘5)
│   │   ├── Save to .......................... clipboard (screen recordings still save as files)
│   │   └── Floating preview thumbnail ....... off
│   │
│   ├── Notifications
│   │   └── Notifications from iPhone
│   │       └── Allow Live Activities ........ on (the other two switches: macOS
│   │                                          default, on; scripts can't set them)
│   │
│   ├── Users & Groups
│   │   └── Guest User ....................... off
│   │
│   ├── Privacy & Security
│   │   ├── Analytics & Improvements
│   │   │   ├── Share Mac Analytics .......... off
│   │   │   ├── Share with app developers .... off
│   │   │   ├── Improve Siri & Dictation ..... off
│   │   │   └── Help Apple improve search .... off
│   │   └── Apple Advertising
│   │       ├── Personalized Ads ............. off
│   │       └── Advertising identifier ....... off
│   │
│   ├── Network
│   │   └── Firewall ......................... on
│   │
│   └── General
│       ├── AirDrop & Continuity
│       │   └── Continuity Camera ............ off      [tools/mac-settings.m]
│       └── Software Update
│           └── Automatic updates ............ all on: check, download, macOS updates,
│                                              App Store apps, security responses and system files
│
├── Finder
│   ├── File name extensions ................. always shown
│   ├── Warn before changing an extension .... on
│   ├── Hidden files ......................... hidden
│   ├── Default view ......................... list
│   ├── Folders first when sorting ........... on
│   ├── Path bar ............................. shown
│   ├── Status bar ........................... hidden
│   ├── Empty Trash after 30 days ............ on
│   ├── Quit Finder (⌘Q) ..................... on
│   ├── Sidebar Favorites .................... ~/Projects added  [tools/mac-settings.m]
│   ├── Icon arrangement ..................... snap to grid (desktop and icon view;
│   │                                          folders with their own saved view keep it)
│   └── Desktop icons for drives ............. none (internal, external, removable, servers)
│
├── Default apps                                                          [darwin.nix]
│   ├── Terminal: Ghostty .................... .command, .tool, executables
│   └── Browser: Zen ......................... http, https, .html, .htm (once)
│
├── Apps
│   ├── Homebrew (upgraded at every switch; apps removed from the list are
│   │   uninstalled, their data kept)                                     [darwin.nix]
│   │   ├── Affinity
│   │   ├── Blender
│   │   ├── Claude Code (`claude`)
│   │   ├── Docker Desktop
│   │   ├── FluidVoice (starts at login by itself: no window, no Dock icon)
│   │   ├── Ghostty
│   │   ├── Microsoft Teams
│   │   ├── WhatsApp
│   │   └── Yubico Authenticator
│   │
│   ├── OmniWM (tiling window manager; Nix, started at login)             [darwin.nix]
│   │   ├── Needs ............................ "System & App Protection Override" (macOS 27.3's
│   │   │                                      name for Accessibility) + Input Monitoring (once)
│   │   ├── Settings ......................... omniwm/settings.luau + init.luau (script) [home.nix]
│   │   │                                      (put back at every update; changes made in
│   │   │                                      OmniWM's Settings window don't last)
│   │   ├── Scrolling (Niri) layout .......... Stage Manager-like: one main window, centred;
│   │   │                                      every window is full width minus 3% for each 
│   │   │                                      side that has a neighbour, which peeks in there;
│   │   │                                      the others wait off screen, not dimmed;
│   │   │                                      presets ½ ⅔ full; no wrap-around at the ends;
│   │   │                                      no arrow or scrolling when hovering an edge
│   │   │                                      new windows: Zen first, Ghostty second, others
│   │   │                                      at the end in the order they opened (init.luau)
│   │   ├── Shortcuts ........................ ⌃⌥ (Control+Option), so ⌥ keeps moving by
│   │   │                                      word in text; only: focus ←↑↓→, move ⇧←↑↓→,
│   │   │                                      raise floating ⇧R; the rest unassigned
│   │   ├── Mouse-wheel column scroll ........ ⌃⌥⇧⌘ + wheel (in effect off; no "off" value)
│   │   ├── Gaps ............................. none
│   │   ├── Animation speed .................. 1.5×
│   │   └── Displays have separate Spaces .... on (required)
│   │
│   └── Zen Browser                                                       [home.nix]
│       ├── Install .......................... Nix, Apple signature kept
│       ├── Extensions (forced)
│       │   ├── AdBlocker for YouTube
│       │   ├── LeechBlock NG
│       │   ├── iCloud Passwords (Apple Passwords)
│       │   ├── uBlock Origin ................... defaults + AdGuard Ads, URL tracking, phishing,
│       │   │                                      annoyances (cookies, pop-ups, widgets, prompts)
│       │   └── Auto Tab Discard ................. unloads tabs idle 1 hour; no 💤 in titles
│       ├── Mod .............................. Left close button
│       ├── Search engine .................... DuckDuckGo
│       ├── DNS over HTTPS ................... off, locked (DNS goes to the blocker) [blocker/]
│       ├── Telemetry and studies ............ off (policies)
│       ├── Built-in password manager ........ off (policy); passwords come from Apple
│       ├── Containers
│       │   ├── Personal (blue, fingerprint)
│       │   └── Work (orange, briefcase)
│       ├── Spaces
│       │   └── Personal (Personal container, dark grey gradient)
│       ├── On close ......................... clears form history only
│       │                                      (keeps history, cookies, cache)
│       └── Preferences
│           ├── Default-browser check ........ off
│           ├── Warn on ⌘Q ................... off
│           ├── Autofill addresses and cards . off
│           ├── Find highlights all matches .. on
│           ├── Sidebar launcher ............. hidden
│           ├── Glance ....................... off
│           ├── Fast swipe ................... off
│           ├── New-tab button in tab list ... hidden
│           ├── Compact mode at startup ...... on
│           └── Theme ........................ follows the system
│
├── Terminal and developer tools                                          [home.nix]
│   ├── Ghostty .............................. Fahrenheit theme on #121212 (very dark grey),
│   │                                          Atkinson Hyperlegible Mono 15.6 pt (120%),
│   │                                          line height +25% (≈1.5), no progress bar
│   ├── zsh
│   │   ├── `update` ......................... update now (sudo nix-macbook-update --now)
│   │   ├── New terminals .................... show a red line while the last update has failed,
│   │   │                                      a yellow one while a blocking change is held
│   │   └── `sudo dns-portal` ................ network's DNS for a Wi-Fi login page (only while
│   │                                          offline; until online or 5 min)
│   ├── git
│   │   ├── Name and email ................... set
│   │   ├── Default branch ................... main
│   │   ├── pull ............................. rebase, auto-stash
│   │   ├── push ............................. sets upstream automatically
│   │   ├── fetch ............................ prunes deleted branches
│   │   ├── diff / merge ..................... histogram / zdiff3 conflicts
│   │   ├── GitHub ........................... fetch over HTTPS, push over SSH
│   │   ├── Signing .......................... SSH key ready, off until turned on
│   │   └── Ignored everywhere ............... .DS_Store, .direnv/
│   ├── glow ................................. Markdown reader: glow FILE.md; ~66 chars a
│   │                                          line, off-white text, pager (glow/reading.json)
│   ├── gh (GitHub CLI) ...................... SSH protocol, answers git's HTTPS logins
│   ├── Telemetry off ........................ Homebrew analytics; Claude Code
│   │                                          telemetry and error reports   [darwin.nix]
│   └── direnv + nix-direnv .................. loads each project's own toolchain
│
├── Website blocking, whole Mac                                         [blocker/]
│   ├── Resolver ............................. dnscrypt-proxy on 127.0.0.1 and ::1; every
│   │                                          network service's DNS; encrypted to public
│   │                                          resolvers with DNSSEC, no logs, no filtering
│   ├── Lists (HaGeZi, daily 12:00) .......... Pro, Threat Intelligence (medium), Social,
│   │                                          NSFW, Gambling (medium), Pop-up ads, Native
│   │                                          Apple, DoH/VPN/Tor/proxy bypass
│   ├── Also blocked ......................... YouTube, Discord, Twitch, Kick, iCloud Private
│   │                                          Relay
│   ├── Allowed .............................. Mullvad (its DNS set to the blocker if installed)
│   ├── Firewall (pf) ........................ DNS (53, 853, 8853) only to this Mac, except
│   │                                          the resolver itself and root
│   ├── Guardian ............................. every minute and on network changes: DNS,
│   │                                          jobs and firewall rule put back
│   │                                          (log: /var/log/nix-macbook/dns-blocker.log)
│   └── Cool-down ............................ 24 h before a loosening change applies
│
└── Background jobs                                       [updater.nix, darwin.nix]
    ├── Daily update, 19:00 (job wakes hourly)
    │   ├── Pulls the repo (GitHub has already built the newest versions)
    │   ├── Builds it; holds it if it loosens website blocking and the cool-down
    │   │   hasn't passed (checked hourly while held)
    │   ├── Applies it, keeps the 3 newest generations
    │   ├── Skips if updated in the last 20 h, the repo has edits, or < 20 GB free
    │   ├── On failure: on-screen alert + red line in new terminals
    │   └── Log: /var/log/nix-macbook/update-DATE.log (also manual runs and skips; 90 days)
    ├── Weekly cleanup, Sunday 03:00
    │   ├── Old Nix generations and unused store paths
    │   ├── Duplicate files hard-linked
    │   ├── Homebrew download cache
    │   ├── Report: same file (space freed)
    │   └── Log: /var/log/nix-macbook/cleanup-DATE.log (90 days)
    └── At login: mac-settings ............... display, keyboard backlight, Night Shift,
                                               charge limit, Finder favorite,
                                               resolution, Continuity Camera
                                               (log: /tmp/mac-settings.log)
```

## On GitHub

```
.github/workflows
├── build.yml ... builds the whole system on a Mac for every push and pull request
│                 (skips docs-only pushes; a newer push cancels an older build)
└── update.yml .. daily at 13:00 New York time (14:00 in summer): updates
                  flake.lock to the newest versions and commits it only if they build
```

## Not set by this config

Privacy permissions (microphone, "System & App Protection Override", formerly Accessibility, which OmniWM and FluidVoice need, and so on), sign-ins, Location
Services, LeechBlock block lists, Zen pinned tabs, SSH keys, Docker's memory and
disk limits, Control Center layout, Xcode, DaVinci Resolve. Also: "Allow
notifications from iPhone" and its sounds (protected store), "Share iCloud
Analytics" (stored in your Apple Account), and "Show on all Spaces" for the
wallpaper (every Space, and the default for new ones, is already black).
