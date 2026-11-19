{ inputs, pkgs, ... }:
{
  imports = [ inputs.zen-browser.homeModules.beta ];

  programs.zen-browser = {
    enable = true;
    setAsDefaultBrowser = true;

    nativeMessagingHosts = [
      inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.swiftdl
    ];
  };
}
