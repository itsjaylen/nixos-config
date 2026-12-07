{ ... }:
{
  imports = [
    ./airvpn.nix
    ./k3s.nix
    ./monitoring.nix
    ./netbird.nix
    ./nix-cache.nix
    ./rex.nix
    ./syncthing.nix
    ./tailscale.nix
  ];
}
