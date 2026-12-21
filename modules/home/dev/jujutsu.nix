{ pkgs, ... }:

{
  programs.jujutsu = {
    enable = true;

    settings = {
      user = {
        name = "itsjaylen";
        email = "bossjaylen145@gmail.com";
      };

      ui = {
        default-command = "log";
        diff-formatter = ":color-words";
        diff-editor = ":builtin";
      };

      git = {
        colocate = true;
      };
    };
  };

  home.packages = with pkgs; [
    jjui
  ];

  programs.fish.shellAliases = {
    j = "jjui";
    js = "jj status";
    jl = "jj log";
    jd = "jj diff";
    jn = "jj new";
    jdesc = "jj describe -m";
    jsq = "jj squash";
    jgf = "jj git fetch";
    jgp = "jj git push";
  };
}
