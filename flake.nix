{
  description = "Jaylen's SlopOS configuration";

  # All inputs are pinned and managed via tack (.tack/pins.toml + .tack/pins.lock.json).
  # Run `tack look` / `tack update` instead of `nix flake update`.
  inputs = { };

  outputs =
    { self }:
    let
      tack = import ./.tack;
      inputs = tack // {
        inherit self;
      };
      inherit (tack) nixpkgs;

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
