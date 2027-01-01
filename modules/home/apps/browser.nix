{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  defaultBrowserMimes = [
    "application/x-extension-shtml"
    "application/x-extension-xhtml"
    "application/x-extension-html"
    "application/x-extension-xht"
    "application/x-extension-htm"
    "x-scheme-handler/unknown"
    "x-scheme-handler/mailto"
    "x-scheme-handler/chrome"
    "x-scheme-handler/about"
    "x-scheme-handler/https"
    "x-scheme-handler/http"
    "application/xhtml+xml"
    "application/json"
    "text/html"
  ];

  browserAssociations = lib.genAttrs defaultBrowserMimes (_: lib.mkDefault [ "zen-beta.desktop" ]);
in
{
  imports = [ inputs.nixium.homeModules.default ];

  programs.nixium.zen = {
    enable = true;

    profileSettings."Default Profile" = {
      # Adopts your existing "Space" and "2" workspaces in place (keeping all tabs/pins).
      # Once adopted, you can freely rename `name`, add `icon`, `container`, or `theme.colors`.
      workspaces = {
        space = {
          name = "Space";
          position = 1;
        };
        second = {
          name = "2";
          position = 2;
        };
      };

      mods = {
        better-find-bar.enable = true;
        better-unloaded-tabs.enable = true;
        better-ctrltab-panel.enable = true;
      };

      keyboardShortcuts = {
        zen-workspace-switch-1 = {
          key = "1";
          modifiers = [ "ctrl" ];
        };
        zen-workspace-switch-2 = {
          key = "2";
          modifiers = [ "ctrl" ];
        };
        zen-workspace-switch-3.key = null;
        zen-workspace-switch-4.key = null;
        zen-workspace-switch-5.key = null;
        zen-workspace-switch-6.key = null;
        zen-workspace-switch-7.key = null;
        zen-workspace-switch-8.key = null;
        zen-workspace-switch-9.key = null;
        zen-workspace-switch-10.key = null;
        key_openAddons = {
          key = "A";
          modifiers = [
            "ctrl"
            "shift"
          ];
        };
      };
    };
  };

  mozilla.firefoxNativeMessagingHosts = [
    inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.swiftdl
  ];

  xdg.mimeApps = {
    associations.added = browserAssociations;
    defaultApplications = browserAssociations;
  };

  home.sessionVariables.BROWSER = "zen-beta";
}
