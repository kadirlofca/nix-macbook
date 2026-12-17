#!/usr/bin/env bash
# Bootstrap a fresh Apple Silicon Mac from this repo.
# The config itself is built by GitHub Actions on every change; this script has
# not been run on a fresh Mac yet.
#
#   curl -fsSL https://raw.githubusercontent.com/kadirlofca/nix-macbook/main/bootstrap.sh | bash
set -euo pipefail

# These repeat `repoUrl`, `host` and `user` in flake.nix (Nix is not installed yet
# here). The repo location is fixed: the nightly updater only looks there.
REPO_URL="https://github.com/kadirlofca/nix-macbook.git"
REPO_DIR="$HOME/Projects/nix-macbook"
HOST="kadir-macbook"
EXPECTED_USER="kadirlofca"
NIX_BIN="/nix/var/nix/profiles/default/bin"

say() { printf '\n==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

[ "$(uname -s)" = Darwin ] || die "this is for macOS"
[ "$(uname -m)" = arm64 ] || die "Apple Silicon only (nixpkgs 26.05 dropped Intel Macs)"
[ "$(id -u)" -ne 0 ] || die "run as your normal user, not root"
[ "$(id -un)" = "$EXPECTED_USER" ] || die "the account name must be '$EXPECTED_USER' (is '$(id -un)')"
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 15 ] || die "macOS 15 or later is required"

say "1/4 Xcode command line tools"
if ! xcode-select -p >/dev/null 2>&1; then
  xcode-select --install || true
  echo "Finish the installer dialog; waiting (up to 30 min)..."
  waited=0
  until xcode-select -p >/dev/null 2>&1; do
    [ "$waited" -lt 1800 ] || die "command line tools not installed; install them and re-run"
    sleep 5; waited=$((waited + 5))
  done
fi

say "2/4 Determinate Nix"
if [ ! -x "$NIX_BIN/nix" ]; then
  curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix \
    | sh -s -- install --no-confirm
fi
export PATH="$NIX_BIN:$PATH"

say "3/4 Config repo -> $REPO_DIR"
if [ -d "$REPO_DIR/.git" ]; then
  git -C "$REPO_DIR" pull --ff-only
elif [ -e "$REPO_DIR" ]; then
  die "$REPO_DIR exists but is not a git clone; move it away and re-run"
else
  mkdir -p "$(dirname "$REPO_DIR")"
  git clone "$REPO_URL" "$REPO_DIR"
fi

# flake.lock is committed and kept current by GitHub (.github/workflows/update.yml).
[ -f "$REPO_DIR/flake.lock" ] || die "flake.lock missing; run the Update workflow on GitHub first"

say "4/4 First switch (nix-darwin + home-manager + Homebrew)"
# nix-darwin moves the stock /etc/zshrc and /etc/bashrc aside itself.
# darwin-rebuild comes from this repo's flake, so everything (nix-darwin and the
# nixpkgs it is built with) is the version flake.lock pins.
sudo "$NIX_BIN/nix" run "$REPO_DIR#darwin-rebuild" -- \
  switch --flake "$REPO_DIR#$HOST"

cat <<'EOF'

Done. Log out and back in once: keyboard, trackpad and menu bar settings apply
at login, and FluidVoice first starts then.

Expect on first use:
  - macOS asks whether to make Zen your default browser: choose Zen
  - Docker Desktop asks you to accept its terms and for your password. Then set
    its memory and disk limits: Docker Desktop > Settings > Resources
  - The firewall asks whether to allow incoming connections, per app
  - macOS lists the new background jobs under Login Items

Still manual (see USER-GUIDE.md):
  - Privacy permissions (e.g. FluidVoice: Microphone + Accessibility)
  - Sign in to Zen, the App Store, iCloud and other accounts
  - Re-enter LeechBlock NG's block lists
  - SSH key for GitHub pushes; then turn on commit signing in home.nix
  - Battery > Options: turn on "Optimize video streaming while on battery"
  - Location Services on (and System Services > Setting time zone), so Night
    Shift can follow sunset
  - Xcode (App Store) and DaVinci Resolve (Blackmagic's site), if needed
EOF
