{ inputs, pkgs, ... }:

let
  sockScript = pkgs.writeShellScriptBin "sock" ''
    set -euo pipefail
    target="''${1:-}"

    if [ -z "$target" ]; then
      mapfile -t sockets < <(find /run/minecraft -maxdepth 1 -type s -name '*.sock' 2>/dev/null | sort)
      if [ "''${#sockets[@]}" -eq 0 ]; then
        echo "No active sockets found in /run/minecraft"
        exit 1
      elif [ "''${#sockets[@]}" -eq 1 ]; then
        target="''${sockets[0]}"
      else
        echo "Select a socket to attach:"
        select s in "''${sockets[@]}"; do
          if [ -n "''${s:-}" ]; then
            target="$s"
            break
          fi
        done
        [ -n "$target" ] || exit 0
      fi
    elif [[ "$target" != /* ]]; then
      target="/run/minecraft/''${target%.sock}.sock"
    fi

    echo "Attaching to $target (Ctrl+b d to detach)..."
    exec ${pkgs.tmux}/bin/tmux -S "$target" attach
  '';
in
{
  imports = [
    inputs.nix-minecraft.nixosModules.minecraft-servers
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

  environment.systemPackages = [ sockScript ];

  # Automatically open firewall ports
  networking.firewall.allowedTCPPorts = [
    25565
    25566
    25567
    8100
  ];
}
