{
  config,
  inputs,
  lib,
  ...
}:

let
  driverVersion = "620.73.04";

  base = config.boot.kernelPackages.nvidiaPackages.mkDriver {
    version = driverVersion;
    sha256_64bit = "sha256-tfLi1dqENbMlOTBAFbib9+si/grsjNaQW3puip+bjxs=";
    openSha256 = "sha256-+GPU2bXC/QWZTt0eH3dTvI0bMAta1GCdU2WFI4E4LWE=";
    settingsSha256 = "sha256-Wrv0F7Eo9X/0Xv5DclI9aIe3FcRtbu9okQJuWBjL8es=";
    usePersistenced = false;
  };

  patchDir = "${inputs.ogkm-experimental}/patches/${driverVersion}";
  seriesLines = lib.filter (
    line: line != "" && !(lib.hasPrefix "#" line)
  ) (lib.splitString "\n" (builtins.readFile "${patchDir}/series"));
  ogkmPatches = map (p: "${patchDir}/${p}") seriesLines;
in
{
  hardware.nvidia.package = base // {
    open = base.open.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ ogkmPatches;
    });
  };

  # Allow read-only RM API lock for alloc, CPU and DMA map/unmap (egl-wayland#164 / ogkm-experimental)
  boot.extraModprobeConfig = ''
    options nvidia NVreg_RegistryDwords="RmRoApiLock=0x27a"
  '';

  # Reduce sysmem fallback fragmentation & direct reclaim stalls when VRAM overflows into RAM
  boot.kernelParams = [ "transparent_hugepage=madvise" ];

  boot.kernel.sysctl = {
    "vm.watermark_scale_factor" = 200;
    "vm.compaction_proactiveness" = 60;
    "vm.watermark_boost_factor" = 15000;
    "vm.min_free_kbytes" = 262144;
  };
}
