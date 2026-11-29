_:

let
  niriConfig = import ./config.nix;
  niriBinds = import ./binds.nix;
  niriRules = import ./rules.nix;
in
{
  imports = [
    ./niri.nix
  ];

  xdg.configFile."niri/config.kdl".text = ''
    ${niriConfig}
    ${niriBinds}
    ${niriRules}
  '';

  xdg.configFile."niri/scripts/uploader.sh" = {
    source = ./scripts/uploader.sh;
    executable = true;
  };

  xdg.configFile."niri/piri.toml" = {
    source = ./piri.toml;
  };

  # Ensure Zen Browser (beta/twilight/stable) and Firefox are treated as single-instance
  # so niri-session-manager does not spawn a new browser window for every saved entry.
  xdg.configFile."niri-session-manager/config.toml" = {
    force = true;
    text = ''
      [single_instance_apps]
      apps = [
        "firefox",
        "zen",
        "zen-beta",
        "zen-twilight",
      ]

      [app_mappings]
      "vesktop" = ["flatpak", "run", "dev.vencord.Vesktop"]
      "discord" = ["flatpak", "run", "com.discordapp.Discord"]
      "slack" = ["flatpak", "run", "com.slack.Slack"]
      "obs" = ["flatpak", "run", "com.obsproject.Studio"]
      "com.mitchellh.ghostty" = ["ghostty"]
      "org.wezfurlong.wezterm" = ["wezterm"]
      "firefox-custom" = ["firefox", "--profile", "default-release"]
    '';
  };
}
