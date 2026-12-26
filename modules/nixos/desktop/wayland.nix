{
  config,
  inputs,
  lib,
  pkgs,
  username,
  ...
}:
let
  cfg = config.custom.desktop.wayland;
in
{
  imports = [
    inputs.luciole.nixosModules.default
    inputs.niri-session-manager.nixosModules.niri-session-manager
    inputs.umbriel.nixosModules.default
  ];

  options.custom.desktop.wayland = {
    enable = lib.mkEnableOption "Wayland compositors (Niri, Umbriel), portals, and desktop integration";
  };

  config = lib.mkIf cfg.enable {
    sops.secrets."slopuploader_upload_key" = {
      sopsFile = ../../../secrets/workstation.yaml;
      owner = username;
      group = "users";
      mode = "0400";
    };

    programs.luciole.enable = true;
    programs.niri.enable = true;
    programs.umbriel.enable = true;
    programs.xwayland.enable = true;
    services.niri-session-manager.enable = true;

    # Only run niri-session-manager in Niri sessions (not under Umbriel)
    systemd.user.services.niri-session-manager.unitConfig.ConditionEnvironment = "NIRI_SOCKET";

    programs.nix-ld = {
      enable = true;
      libraries = with pkgs; [
        libxi
        libx11
        libxext
        libxrender
        libxtst
      ];
    };

    environment.sessionVariables = {
      # Force Electron / Chromium apps to run natively on Wayland
      NIXOS_OZONE_WL = "1";

      # Render using Wayland backends for GTK/Qt
      MOZ_ENABLE_WAYLAND = "1";
      QT_QPA_PLATFORM = "wayland;xcb";
      GDK_BACKEND = "wayland,x11,*";

      # Desktop session metadata (XDG_CURRENT_DESKTOP is set by each compositor session)
      XDG_SESSION_TYPE = "wayland";
      LD_LIBRARY_PATH = "${pkgs.libglvnd}/lib";
      __GL_THREADED_OPTIMIZATIONS = "0";
    };

    environment.systemPackages = with pkgs; [
      xwayland-satellite
      kdePackages.kio
      kdePackages.kio-extras
      libnotify
      wl-clipboard
    ];

    services.dbus = {
      enable = true;
      implementation = "broker";
      packages = [ pkgs.nautilus ];
    };

    # Use Hyprland's portal for Niri to avoid wlr's first-frame bug
    xdg = {
      mime.enable = true;
      portal = {
        enable = true;
        xdgOpenUsePortal = true;
        extraPortals = lib.mkForce (
          [
            pkgs.xdg-desktop-portal-hyprland
            pkgs.xdg-desktop-portal-gtk
          ]
          ++ lib.optional (config.programs.luciole.package != null) config.programs.luciole.package
          ++ lib.optional (
            config.programs.umbriel.portalPackage != null
          ) config.programs.umbriel.portalPackage
        );
        config = {
          niri = lib.mkForce {
            default = [
              "hyprland"
              "gtk"
            ];
            "org.freedesktop.impl.portal.FileChooser" = [
              "luciole"
              "gtk"
            ];
            "org.freedesktop.impl.portal.ScreenCast" = [ "hyprland" ];
            "org.freedesktop.impl.portal.Screenshot" = [ "hyprland" ];
          };
        };
      };
    };
  };
}
