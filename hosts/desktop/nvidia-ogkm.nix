{ config, ... }:

let
  base = config.boot.kernelPackages.nvidiaPackages.mkDriver {
    version = "620.73.04";
    sha256_64bit = "sha256-tfLi1dqENbMlOTBAFbib9+si/grsjNaQW3puip+bjxs=";
    openSha256 = "sha256-dV8vzniUl3UJoG2Q3KdoUJigLRuQeTniUfB670gb1Mw=";
    settingsSha256 = "sha256-Wrv0F7Eo9X/0Xv5DclI9aIe3FcRtbu9okQJuWBjL8es=";
    usePersistenced = false;
  };

  # Patches exported from the ogkm repo you cloned.
  # The patches in patches/620.73.04/ are already in the correct format for git am.
  ogkmPatches = map (p: /home/jaylen/gits/ogkm-experimental/patches/620.73.04/${p}) [
    # List the patch filenames you want to apply here, e.g.:
    # "0001-nvidia-refuse-page-less-dma-buf-exports-for-static-importers-too.patch"
    # "0002-nvidia-don-t-give-a-second-GPU-the-DMA-addresses-of-an-imported-buffer.patch"
    # ...
  ];
in
{
  hardware.nvidia.package = base // {
    open = base.open.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ ogkmPatches;
    });
  };
}
