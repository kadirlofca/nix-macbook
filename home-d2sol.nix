# The work user, d2sol: a standard (non-admin) macOS account, so everything
# work-related stays in /Users/d2sol and goes away when the user is deleted.
# Shared settings (terminal, window manager, wallpaper) are in home-common.nix.
{ config, pkgs, ... }: {
  imports = [ ./home-common.nix ];

  programs.git.settings.user.name = "Kadir Lofca";
  # The work email is set by hand with: git config --global user.email ...
  # (kept out of this public repo).

  # Azure DevOps only accepts RSA keys (checked 2026-12). The key itself is
  # made by hand, once, as d2sol:
  #   ssh-keygen -t rsa -b 4096 -f ~/.ssh/id_rsa_azure
  # and its .pub added in Azure DevOps → User settings → SSH public keys.
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    matchBlocks."ssh.dev.azure.com" = {
      identityFile = "~/.ssh/id_rsa_azure";
      identitiesOnly = true;
      extraOptions = {
        AddKeysToAgent = "yes";
        UseKeychain = "yes"; # passphrase kept in d2sol's keychain
      };
    };
  };
}
