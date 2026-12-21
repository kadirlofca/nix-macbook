#!/usr/bin/env bash
# Bootstrap a fresh Apple Silicon Mac from this repo.
# The config itself is built by GitHub Actions on every change; this script has
# not been run on a fresh Mac yet.
#
#   curl -fsSL https://raw.githubusercontent.com/kadirlofca/nix-macbook/main/bootstrap.sh | bash
set -euo pipefail

# `host` and `user` repeat flake.nix (Nix is not installed yet here). The repo
# location is fixed: `update` and home.nix look there.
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
# nix-darwin moves the stock /etc/zshrc and /etc/bashrc aside itself. The
# Nix installer's /etc/nix/nix.custom.conf (comments only) is now written by
# Determinate's nix-darwin module; nix-darwin refuses to replace a file it
# didn't write, so it is renamed the way nix-darwin's message asks.
if [ -f /etc/nix/nix.custom.conf ] && [ ! -L /etc/nix/nix.custom.conf ]; then
  sudo mv /etc/nix/nix.custom.conf /etc/nix/nix.custom.conf.before-nix-darwin
fi
# darwin-rebuild comes from this repo's flake, so everything (nix-darwin and the
# nixpkgs it is built with) is the version flake.lock pins.
sudo "$NIX_BIN/nix" run "$REPO_DIR#darwin-rebuild" -- \
  switch --flake "$REPO_DIR#$HOST"

cat <<'EOF'

Done. Log out and back in once: keyboard, trackpad and menu bar settings apply
at login, and FluidVoice first starts then.

Next: the rest of FRESH-MAC.md in the repo (permissions, accounts, mail,
SSH key, and the few settings the config can't make):
  https://github.com/kadirlofca/nix-macbook/blob/main/FRESH-MAC.md
EOF
