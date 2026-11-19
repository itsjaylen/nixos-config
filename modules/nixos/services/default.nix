{ ... }:
{
  imports = [
    ./k3s.nix
    ./monitoring.nix
    ./syncthing.nix
    ./tailscale.nix
  ];
}
