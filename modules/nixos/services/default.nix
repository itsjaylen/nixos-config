{ ... }:
{
  imports = [
    ./airvpn.nix
    ./k3s.nix
    ./monitoring.nix
    ./netbird.nix
    ./syncthing.nix
    ./tailscale.nix
  ];
}
