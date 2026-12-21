{ pkgs, inputs, ... }:

let
  lutris-unwrapped = pkgs.lutris-unwrapped.overrideAttrs (oldAttrs: {
    postPatch = (oldAttrs.postPatch or "") + ''
      substituteInPlace lutris/util/display.py \
        --replace-fail 'if LIB_GNOME_DESKTOP_AVAILABLE:' \
                       'if LIB_GNOME_DESKTOP_AVAILABLE and hasattr(GnomeDesktop, "RRScreen"):'
    '';
  });

  lutris = pkgs.lutris.override { inherit lutris-unwrapped; };
in
{
  imports = [
    (inputs.fmm.homeManagerModules.default or inputs.fmm.homeManagerModules.fmm
      or inputs.fmm.homeModules.default or inputs.fmm.homeModules.fmm
    )
  ];

  programs.lutris = {
    enable = true;
    package = lutris;

    extraPackages = with pkgs; [
      winetricks
      p7zip
    ];

    winePackages = with pkgs; [
      wineWow64Packages.staging
    ];
  };

  home.packages = with pkgs; [
    ## Minecraft
    (prismlauncher.override {
      jdks = [
        temurin-bin-21
        temurin-bin-25
        temurin-bin-17
        temurin-bin-8
      ];
    })
    lunar-client
    flatpak # TODO MOVE LATER WITH SOBER

    ## Support Tools
    mangohud
    protonup-qt
    inputs.amethyst-mod-manager.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];

  programs.fmm = {
    enable = true;
    package = inputs.fmm.packages.${pkgs.stdenv.hostPlatform.system}.fmm;
    desktop.enable = true;
    settings = {
      factorio_version = "2.1";
      link_mode = "reflink";
      concurrency = 8;
      cache_ttl_hours = 24;
      auto_sync_catalog = true;
      auto_sync_interval_hours = 0;
      auto_backup_on_activate = true;
      auto_sync_settings_back = true;
      default_space_age = true;
      default_portal_sort = "downloads";
      auto_resolve_deps = true;
      compression = {
        enabled = true;
        mode = "auto";
        level = 2;
        min_size_mb = 1;
        min_savings_percent = 2;
        auto_optimize_on_ingest = false;
        cold_dedup = true;
        auto_cold_dedup = true;
      };
      retention = {
        enabled = true;
        days = 30;
        max_versions_per_mod = 5;
        max_snapshots = 15;
        auto_snapshot_on_update = true;
        auto_prune = true;
      };
      web = {
        addr = "127.0.0.1:4777";
        open_browser = true;
        cache_thumbnails = true;
        show_thumbnails = true;
        thumbnail_cache_mb = 150;
        compact = false;
        ui_scale = 100;
      };
      desktop = {
        width = 1120;
        height = 720;
        start_state = "normal";
        frameless = false;
        disable_dmabuf_renderer = true;
        clear_wayland_hints = true;
      };
      keybinds = {
        quit = [
          "q"
          "ctrl+c"
        ];
        launch_pack = [ "L" ];
        rollback_mod = [ "b" ];
        snapshot_pack = [ "s" ];
        toggle_mod = [
          " "
          "enter"
        ];
      };
    };
  };
}
