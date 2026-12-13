{
  inputs,
  pkgs,
  ...
}:
let
  tack = import ../.tack;
in
{
  discord-phoenix = pkgs.callPackage "${tack.discord-phoenix-pr}/pkgs/by-name/di/discord-phoenix/package.nix" { };
  maple-mono-custom = pkgs.callPackage ./maple-mono { inherit inputs; };
  rustlog = pkgs.callPackage ./rustlog { inherit inputs; };
  swiftdl = pkgs.callPackage ./swiftdl { inherit inputs; };
}