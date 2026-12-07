{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.services.rex;
  rexPkg = inputs.rex.packages.${pkgs.stdenv.hostPlatform.system}.rex;
  terminfoDirs = "${rexPkg}/share/terminfo:";
in
{
  options.custom.services.rex = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install the Rex terminal multiplexer and run a persistent per-user Rex server.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ rexPkg ];

    # Keep user systemd services (and Rex sessions) alive across SSH/Wayland logouts.
    custom.user.linger = lib.mkDefault true;

    # Prevent TERM=xterm-rex from breaking remote hosts that lack Rex's terminfo.
    programs.ssh.extraConfig = lib.mkBefore ''
      Include ${rexPkg}/share/rex/ssh_config.d/50-rex.conf
    '';

    # Persistent per-user Rex server (matches Rex's official user unit on
    # $XDG_RUNTIME_DIR/rex/server.sock so both local `rex-rune` and remote
    # `ssh://jaylen@<host>` connections attach automatically).
    systemd.user.services.rex = {
      description = "Rex Server";
      documentation = [ "https://superlogical.com" ];
      after = [ "network-online.target" ];
      wantedBy = [ "default.target" ];

      # Never kill running Rex sessions during nixos-rebuild / deploy-rs switches.
      restartIfChanged = false;

      environment = {
        TERMINFO_DIRS = terminfoDirs;
        GODEBUG = "";
        REX_CGROUP_DELEGATED = "1";
      };

      serviceConfig = {
        Type = "notify";
        NotifyAccess = "main";
        ExecStart = "${lib.getExe rexPkg} server run --log-format text";
        Restart = "on-failure";
        RestartSec = "5s";
        KillMode = "mixed";
        OOMPolicy = "continue";
        OOMScoreAdjust = 0;
        Delegate = true;
        DelegateSubgroup = "server";
      };
    };
  };
}
