{ ... }:
{
  imports = [
    ./backrest.nix
    ./clickhouse.nix
    ./filebrowser.nix
    ./garage.nix
    ./postgresql.nix
    ./redis.nix
    ./restic.nix
  ];
}
