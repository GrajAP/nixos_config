# What each `fleet.theme` value looks like. Shared by the system Stylix config
# and home-manager (as the `look` argument), so a cursor or icon set is named once.
{pkgs}: {
  catppuccin-mocha = {
    framed = false;
    scheme = ./theme.yaml;
    wallpaper = ./nix-black-4k.png;
    cursor = {
      package = pkgs.catppuccin-cursors.mochaBlue;
      name = "catppuccin-mocha-blue-cursors";
    };
    icons = pkgs.catppuccin-papirus-folders;
    fonts = {};
    terminalOpacity = 0.8;
  };

  porsche-mist = {
    # The bar continues as a thin frame around the screen and panels grow out of
    # it. Windows are tinted glass over the blurred wallpaper.
    framed = true;
    # Near-black of the bar, the screen frame and every panel joined to it.
    shell = "#060c0f";
    scheme = ./porsche-mist.yaml;
    # Speedhunters photo, fetched instead of committed because the repo is
    # public. The noise hides the banding an 8-bit panel shows in the fog.
    wallpaper = let
      photo = pkgs.fetchurl {
        url = "https://w.wallhaven.cc/full/6q/wallhaven-6qo6zl.jpg";
        hash = "sha256-/ehTtlgQFrEFHLpAbwDc8KA0VK9PWzztsNydDUOFemQ=";
      };
    in
      pkgs.runCommand "porsche-mist.jpg" {nativeBuildInputs = [pkgs.imagemagick];} ''
        magick ${photo} -crop 1920x1080+0+100 +repage \
          -seed 911 -attenuate 0.05 +noise Gaussian -sampling-factor 4:4:4 -quality 95 "$out"
      '';
    # Same frame after dusk for sunset to sunrise, synced by night-light.
    nightWallpaper = let
      photo = pkgs.fetchurl {
        url = "https://w.wallhaven.cc/full/6q/wallhaven-6qo6zl.jpg";
        hash = "sha256-/ehTtlgQFrEFHLpAbwDc8KA0VK9PWzztsNydDUOFemQ=";
      };
    in
      pkgs.runCommand "porsche-mist-night.jpg" {nativeBuildInputs = [pkgs.imagemagick];} ''
        magick ${photo} -crop 1920x1080+0+100 +repage \
          -colorspace RGB \
          -channel R -evaluate Multiply 0.24 \
          -channel G -evaluate Multiply 0.30 \
          -channel B -evaluate Multiply 0.38 \
          +channel \
          -gamma 0.90 \
          -colorspace sRGB \
          -modulate 100,88,100 \
          -sigmoidal-contrast 2.5x22% \
          \( -size 1920x1080 radial-gradient:"rgba(0,0,0,0)-rgba(3,9,13,0.48)" \) \
          -compose Over -composite \
          -seed 911 -attenuate 0.03 +noise Gaussian \
          -sampling-factor 4:4:4 -quality 95 "$out"
      '';
    nightBackground = "#071218";
    dayTerminalOpacity = 0.96;
    nightTerminalOpacity = 0.82;
    cursor = {
      package = pkgs.bibata-cursors;
      name = "Bibata-Modern-Classic";
    };
    icons = pkgs.papirus-icon-theme.override {color = "bluegrey";};
    # The same two families as Quickshell and Obsidian.
    fonts = {
      sansSerif = {
        package = pkgs.lexend;
        name = "Lexend";
      };
      monospace = {
        package = pkgs.maple-mono.NF;
        name = "Maple Mono NF";
      };
      sizes.applications = 11;
    };
    terminalOpacity = 0.86;
  };
}
