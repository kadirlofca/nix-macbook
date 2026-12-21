# Fresh Mac checklist

Everything to do on a new Mac, in order. The config handles the rest
([SETTINGS.md](SETTINGS.md) lists what it manages).

## 1. Setup Assistant

- [ ] Create the account with the short name **`kadirlofca`** (the config and
      `bootstrap.sh` expect exactly this name)
- [ ] Sign in with your Apple Account (iCloud)
- [ ] Turn on FileVault when asked
- [ ] Turn on Location Services (Night Shift follows sunset with it)

## 2. Install the config

- [ ] Open Terminal and run:
      ```sh
      curl -fsSL https://raw.githubusercontent.com/kadirlofca/nix-macbook/main/bootstrap.sh | bash
      ```
      It installs the Xcode command line tools (finish their installer
      dialog), Determinate Nix, clones this repo to `~/Projects/nix-macbook` and
      applies the config. Stay at the Mac: it asks for your password and Touch ID.
- [ ] When macOS says **"… would like to administer your computer"**, choose
      **Allow**. It's the website blocker's service account being created.
- [ ] When Homebrew asks for your password (installer packages for Mullvad VPN and Microsoft Teams, and Docker's command-line links), enter it
- [ ] When macOS asks whether to make **Zen** the default browser, choose Zen
- [ ] **Log out and back in** (keyboard, trackpad and menu bar settings apply at
      login; FluidVoice starts then)
- [ ] Open Ghostty and run `update` once. It sets the Lock Screen password delay,
      which needs your password, and confirms `update` works

## 3. Permissions (System Settings › Privacy & Security)

- [ ] **App Management**: add **Ghostty**. Only `brew upgrade --cask` (for
      Blender and Yubico Authenticator) replaces apps from the terminal;
      `update` never does
- [ ] **OmniWM**: "System & App Protection Override" (formerly Accessibility)
      and Input Monitoring
- [ ] **FluidVoice**: Microphone and "System & App Protection Override"
- [ ] **Location Services › System Services › Setting time zone**: on
- [ ] Allow or deny the firewall's per-app prompts as they come
- [ ] Glance at **General › Login Items**: the config's background jobs are
      listed there; leave them on

## 4. Accounts

- [ ] **Mail**: System Settings › Internet Accounts › Add Account, once per
      account: Outlook.com and Microsoft 365 as **Microsoft Exchange**, Gmail
      as **Google**
- [ ] **App Store**: sign in
- [ ] **Zen**: sign in to sync if you use it; open the **iCloud Passwords**
      extension and pair it with Apple Passwords
- [ ] **Mullvad VPN**: log in with your account number. Its DNS is set to the
      website blocker by itself. Leave that setting alone
- [ ] **Microsoft Teams**, **WhatsApp**: sign in
- [ ] **Yubico Authenticator**: add your keys/accounts
- [ ] **Docker Desktop**: accept its terms, then set memory and disk limits
      (Settings › Resources)
- [ ] **Claude Code**: run `claude` and sign in

## 5. GitHub and SSH

- [ ] Make an SSH key: `ssh-keygen -t ed25519`
- [ ] Add `~/.ssh/id_ed25519.pub` to GitHub (Settings › SSH and GPG keys), as an
      authentication key, and also as a signing key if you'll sign commits
- [ ] `gh auth login`
- [ ] Optional: commit signing. Set `signByDefault = true` in `home.nix`, commit,
      `update`

## 6. Things the config can't set

- [ ] **Zen pinned tabs**: pin what you use
- [ ] **Wallpaper**: "Show on all Spaces" if you want it (already black)
- [ ] **Lock screen clock**: font and weight (Wallpaper › Clock Appearance)
- [ ] **Notifications from iPhone**: "Allow notifications from iPhone" and sounds
- [ ] **Control Center**: arrange it as you like
- [ ] **Menu bar icons of apps** (System Settings › Menu Bar › Menu Bar
      Controls): turn off Docker, FluidVoice, LM Studio, OmniWM and Yubico
      Authenticator. macOS keeps these switches in a protected store no config
      can write
- [ ] **Work VPN or tools**: if a work site or tool doesn't load, it may be
      blocked: add its domain to `blocker/allowed-domains.txt`, commit, `update`
- [ ] If needed: **Xcode** (App Store), **DaVinci Resolve** (Blackmagic's site)

## 7. Check it worked

- [ ] `dig +short youtube.com` answers "This query has been locally blocked";
      `dig +short github.com` gives an address
- [ ] `darwin-version --configuration-revision` shows the latest commit
- [ ] Dock on the right, menu bar hides itself, OmniWM tiles new windows
- [ ] Zen opens with uBlock Origin, AdBlocker for YouTube, Auto Tab
      Discard and iCloud Passwords installed
