{ ... }:
{
  programs.noctalia.enable = true;

  xdg.configFile."noctalia/settings.json".text = builtins.readFile ./settings.json;
}
