{ ... }:
{
  imports = [
    ./k3s.nix
    ./monitoring.nix
    ./netbird.nix
    ./syncthing.nix
    ./tailscale.nix
  ];
}
