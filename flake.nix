{
  description = "Jaylen's SlopOS configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    nix-minecraft = {
    url = "github:Infinidoge/nix-minecraft";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    winchain.url = "github:bytez1337/winchain";

    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-gaming.url = "github:fufexan/nix-gaming";
    nix-flatpak.url = "github:gmodena/nix-flatpak";

    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    maple-mono = {
      url = "github:subframe7536/maple-font?ref=v7.8";
      flake = false;
    };

    rustlog = {
      url = "git+https://github.com/Julia-Roman/rustlog?ref=firehose&submodules=1";
      flake = false;
    };

    amethyst-mod-manager = {
      url = "github:ChrisDKN/Amethyst-Mod-Manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    spicetify-nix = {
      url = "github:Gerg-L/spicetify-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    superfile.url = "github:yorukot/superfile";
    zen-browser.url = "github:0xc000022070/zen-browser-flake/beta";

    niri = {
      url = "github:sodiboo/niri-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    niri-session-manager = {
      url = "github:MTeaHead/niri-session-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    piri = {
      url = "github:Asthestarsfalll/piri";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    microvm = {
      url = "github:astro/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    slopuploader = {
      url = "git+https://git.itsjaylen.com/itsjaylen/SlopUploader.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    twitch-event-listener = {
      url = "git+https://git.itsjaylen.com/itsjaylen/twitch-event-listener.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ingestgo = {
      url = "git+http://192.168.50.188:3000/itsjaylen/ingestgo.git?ref=v2";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    fmm = {
      url = "git+http://192.168.50.188:3000/itsjaylen/FactorioModManager.git?ref=dev";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    elden-ring-convergence = {
      url = "github:ruzbyte/elden-ring-convergence-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    bootvine = {
      url = "git+https://codeberg.org/wvhulle/bootvine";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ogkm-experimental = {
      url = "github:kakra/ogkm-experimental";
      flake = false;
    };

    umbriel.url = "github:noctalia-dev/umbriel/cachix";

    community-umbriel-shaders = {
      url = "github:noctalia-dev/community-umbriel-shaders";
      flake = false;
    };

    aiometadata = {
      url = "github:itsjaylen/aiometadata";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    aiostreams = {
      url = "github:itsjaylen/AIOStreams";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    rex.url = "https://pkgs.superlogical.com/rex/nix/stable.tar.gz";

    rex-rune.url = "github:shuv1337/rex-rune";

    deploy-rs = {
      url = "github:serokell/deploy-rs";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      nixpkgs,
      self,
      ...
    }@inputs:
    let
      username = "jaylen";
      system = "x86_64-linux";

      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };

      mkHost =
        {
          host,
          workstation ? false,
        }:
        nixpkgs.lib.nixosSystem {
          inherit system;

          specialArgs = {
            inherit
              self
              inputs
              username
              host
              ;
          };

          modules = [
            ./modules/nixos
            ./hosts/${host}
          ]
          ++ nixpkgs.lib.optionals workstation [
            ./modules/nixos/profiles/workstation.nix
          ];
        };

      mkDeployNode = hostName: hostname: {
        inherit hostname;
        sshUser = "root";
        autoRollback = true;
        magicRollback = true;
        confirmTimeout = 60;

        profiles.system = {
          user = "root";
          path = inputs.deploy-rs.lib.${system}.activate.nixos self.nixosConfigurations.${hostName};
        };
      };
    in
    {
      packages.${system} = import ./pkgs { inherit inputs pkgs; };

      nixosConfigurations =
        (nixpkgs.lib.genAttrs [
          "desktop"
          "laptop"
        ] (host: mkHost { inherit host; workstation = true; }))
        // (nixpkgs.lib.genAttrs [
          "server"
          "k3s-agent"
          "compute"
        ] (host: mkHost { inherit host; }));

      deploy.nodes = {
        server = mkDeployNode "server" "192.168.50.188";
        compute = mkDeployNode "compute" "192.168.50.232";
        k3s-agent = mkDeployNode "k3s-agent" "192.168.50.239";
      };

      # Intentionally omitting `deployChecks self.deploy` from `checks.${system}`:
      # deploy-rs runs `checks.${system}` before every single-host deploy, which
      # otherwise evaluates and builds all 3 server closures on `deploy .#server`.

      formatter.${system} = pkgs.treefmt.withConfig {
        runtimeInputs = with pkgs; [
          deadnix
          nixfmt
          taplo
          go
          shfmt
        ];

        settings.treefmt.configFiles = [
          ./treefmt.toml
        ];
      };
    };
}
