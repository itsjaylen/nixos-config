{ ... }:
{
  imports = [
    ./immich.nix
    ./ingestgo.nix
    ./mediamtx.nix
    ./minecraft
    ./obs.nix
    ./rustlog.nix
    ./twitch-event-listener.nix
    ./aiometadata.nix
    ./aiostreams.nix
  ];
}
