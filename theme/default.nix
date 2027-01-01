{
  config,
  pkgs,
  ...
}: let
  look = (import ./looks.nix {inherit pkgs;}).${config.fleet.theme};
in {
  stylix = {
    enable = true;
    autoEnable = true;
    base16Scheme = look.scheme;
    polarity = "dark";
    cursor = look.cursor // {size = 24;};
    image = look.wallpaper;
    inherit (look) fonts;

    targets.kmscon.enable = false;

    opacity = {
      applications = 1.0;
      terminal = look.terminalOpacity;
      desktop = 1.0;
      popups = 0.8;
    };
  };
}
