{
  inputs,
  pkgs,
  username,
  ...
}:
{
  nixpkgs = {
    config.allowUnfree = true;
    overlays = [
      (
        _final: prev:
        import ../../../pkgs {
          inherit inputs;
          pkgs = prev;
        }
      )
    ];
  };

  nix.settings = {
    auto-optimise-store = true;
    download-buffer-size = 524288000;
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    substituters = [
      "https://nix-community.cachix.org"
      "https://nix-gaming.cachix.org"
      "https://noctalia.cachix.org"
      "https://rex-rune.cachix.org"
      "https://nixium.cachix.org"
      # https://cache.nixos.org and https://nyx-cache.chaotic.cx/ are
      # added automatically by NixOS defaults and the Chaotic module.
    ];
    trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "nix-gaming.cachix.org-1:nbjlureqMbRAxR1gJ/f3hxemL9svXaZF/Ees8vCUUs4="
      "lantian:EeAUQ+W+6r7EtwnmYjeVwx5kOGEBpjlBfPlzGlTNvHc="
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
      "rex-rune.cachix.org-1:a4YAUumUdnqntmKL5x1x7tg5v6JQ7Th2S8oBIZlO71E="
      "nixium.cachix.org-1:4oUyDNpsp/YOKD5qrHs+UuNLRyhgeL4rebshFmhZVlE="
    ];
  };

  programs.nh = {
    enable = true;
    clean = {
      enable = true;
      extraArgs = "--keep-since 7d --keep 5";
    };
    flake = "/home/${username}/nixos-config";
  };

  programs.tack = {
    enable = true;
    nixConfTokens = true;
    # Also bake in the default so existing Wayland/Fish shells pick it up
    # immediately after a switch without requiring a full re-login.
    package = pkgs.symlinkJoin {
      name = "tack";
      paths = [ pkgs.tack ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/tack \
          --set-default TACK_NIX_CONF_TOKENS 1
      '';
    };
  };

  environment.systemPackages = with pkgs; [
    wget
    git
  ];
}
