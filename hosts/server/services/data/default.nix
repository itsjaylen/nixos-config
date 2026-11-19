{ ... }:
{
  imports = [
    ./clickhouse.nix
    ./garage.nix
    ./postgresql.nix
    ./redis.nix
    ./restic.nix
  ];
}
