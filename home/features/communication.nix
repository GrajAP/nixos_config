{pkgs, ...}: {
  home.packages = with pkgs; [
    proton-pass
    signal-desktop
    vesktop
  ];
}
