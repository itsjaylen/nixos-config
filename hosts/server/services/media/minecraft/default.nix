{ inputs, ... }:

{
  imports = [
    inputs.nix-minecraft.nixosModules.minecraft-servers
    ./rex.nix
    # ./vanilla.nix
    # ./cobblemon.nix
    # ./modded.nix
    # ./youer.nix
    # ./youer264.nix
    ./paper264.nix
    # ./packwiztest.nix
  ];

  nixpkgs.overlays = [
    inputs.nix-minecraft.overlay
  ];

  services.minecraft-servers = {
    enable = true;
    eula = true;
  };

  # Automatically open firewall ports
  networking.firewall.allowedTCPPorts = [
    25565
    25566
    25567
    8100
  ];
}
