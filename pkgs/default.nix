{
  inputs,
  pkgs,
  ...
}:
let
  discord-phoenix = pkgs.callPackage "${inputs.discord-phoenix-pr}/pkgs/by-name/di/discord-phoenix/package.nix" { };
in
{
  inherit discord-phoenix;
  sunbird = pkgs.callPackage ./sunbird {
    inherit discord-phoenix;
    sunbirdSrc = inputs.sunbird;
    sunbirdLoader = inputs.sunbird-loader;
  };
  maple-mono-custom = pkgs.callPackage ./maple-mono { inherit inputs; };
  rustlog = pkgs.callPackage ./rustlog { inherit inputs; };
  swiftdl = pkgs.callPackage ./swiftdl { inherit inputs; };
}
