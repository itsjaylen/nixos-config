{ inputs, username, ... }:
{
  imports = [
    inputs.elden-ring-convergence.nixosModules.default
  ];

  programs.elden-ring-convergence = {
    enable = true;
    user = username;
    installDirectory = "/home/${username}/Games/ConvergenceER";
  };
}
