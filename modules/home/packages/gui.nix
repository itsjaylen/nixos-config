{ inputs, pkgs, ... }:

let
  obs-cuda = pkgs.obs-studio.override {
    cudaSupport = true;
  };
in
{
  # Configure OBS natively via Home Manager
  programs.obs-studio = {
    enable = true;
    package = obs-cuda;
    plugins = with pkgs.obs-studio-plugins; [
      obs-pipewire-audio-capture
      obs-vkcapture
      obs-vaapi # Hardware acceleration & PipeWire capture support
    ];
  };

  home.packages = with pkgs; [
    ## Multimedia
    inputs.aiostreams.packages.${pkgs.stdenv.hostPlatform.system}.aiostreams-desktop
    media-downloader
    pavucontrol
    video-trimmer
    gpu-screen-recorder-gtk

    ## Office
    libreoffice

    ## Utility
    dconf-editor
    popsicle
    # Cargo 1.100+ nests build-script OUT_DIR one level deeper (build/<crate>/<hash>/out),
    # so magpie-platform-linux/build.rs resolves OUT_DIR/../../native inside build/magpie-platform-linux/.
    (mission-center.overrideAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        if [ ! -e "$NIX_BUILD_TOP/source/build/subprojects/magpie/src/debug/build/magpie-platform-linux/native" ]; then
          mkdir -p "$NIX_BUILD_TOP/source/build/subprojects/magpie/src/debug/build/magpie-platform-linux"
          ln -s ../native "$NIX_BUILD_TOP/source/build/subprojects/magpie/src/debug/build/magpie-platform-linux/native"
        fi
      '';
    })) # GUI resources monitor
    zenity
    zed-editor
    satty
    swiftdl
  ];
}
