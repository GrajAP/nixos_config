{
  config,
  fleet,
  lib,
  look,
  pkgs,
  ...
}: let
  jq = "${pkgs.jq}/bin/jq";
  # The styles are Catppuccin ports. Other themes swap its colors for their own,
  # in every notation the files use.
  mocha = {
    rosewater = "f5e0dc";
    flamingo = "f2cdcd";
    pink = "f5c2e7";
    mauve = "cba6f7";
    red = "f38ba8";
    maroon = "eba0ac";
    peach = "fab387";
    yellow = "f9e2af";
    green = "a6e3a1";
    teal = "94e2d5";
    sky = "89dceb";
    sapphire = "74c7ec";
    blue = "89b4fa";
    lavender = "b4befe";
    text = "cdd6f4";
    subtext1 = "bac2de";
    subtext0 = "a6adc8";
    overlay2 = "9399b2";
    overlay1 = "7f849c";
    overlay0 = "6c7086";
    surface2 = "585b70";
    surface1 = "45475a";
    surface0 = "313244";
    base = "1e1e2e";
    mantle = "181825";
    crust = "11111b";
  };
  palette =
    lib.mapAttrs (_: lib.removePrefix "#")
    (import ../../theme/catppuccin-map.nix config.lib.stylix.colors.withHashtag
      // {
        # Blue is the accent in these ports.
        blue = config.lib.stylix.colors.base0D;
        mantle = look.shell;
        crust = look.shell;
      });
  notations = hex: let
    rgb = map (at: toString (lib.fromHexString (builtins.substring at 2 hex))) [0 2 4];
  in
    [hex (lib.toUpper hex)] ++ map (separator: lib.concatStringsSep separator rgb) [", " "," " "];
  names = builtins.attrNames mocha;
  recolor = file:
    if fleet.theme == "catppuccin-mocha"
    then file
    else
      pkgs.writeText (baseNameOf file) (builtins.replaceStrings
        (lib.concatMap (name: notations mocha.${name}) names)
        (lib.concatMap (name: notations palette.${name}) names)
        (builtins.readFile file));

  discordDarkmodeCss = recolor ./ferdium-discord-darkmode.css;
  discordWebviewJs = ./ferdium-discord-webview.js;
  discordIndexJs = ./ferdium-discord-index.js;
  discordNotificationCompatJs = ./ferdium-discord-notification-compatibility.js;
  gmailDarkmodeCss = recolor ./ferdium-gmail-darkmode.css;
  whatsappDarkmodeCss = recolor ./ferdium-whatsapp-darkmode.css;
  protonMailDarkmodeCss = recolor ./ferdium-proton-mail-darkmode.css;
  instagramDarkmodeCss = recolor ./ferdium-instagram-darkmode.css;
  messengerIndexJs = ./ferdium-messenger-index.js;
  messengerWebviewJs = ./ferdium-messenger-webview.js;
  facebookIndexJs = ./ferdium-facebook-index.js;
in {
  home.activation.ferdiumCatppuccin = lib.hm.dag.entryAfter ["writeBoundary"] ''
        recipes_dir="$HOME/.config/Ferdium/recipes"

        # 1. Setup Discord recipe with persistent theme & version pinning
        discord_dir="$recipes_dir/discord"
        mkdir -p "$discord_dir"

        # Copy Catppuccin stylesheet to service.css, darkmode.css, and user.css
        cp -f "${discordDarkmodeCss}" "$discord_dir/service.css"
        cp -f "${discordDarkmodeCss}" "$discord_dir/darkmode.css"
        cp -f "${discordDarkmodeCss}" "$discord_dir/user.css"

        # Copy persistent webview and index scripts
        cp -f "${discordWebviewJs}" "$discord_dir/webview.js"
        cp -f "${discordIndexJs}" "$discord_dir/index.js"
        cp -f "${discordNotificationCompatJs}" "$discord_dir/notification-compatibility.js"

        # Write user.js for DOM readiness fallback
        cat << 'EOF' > "$discord_dir/user.js"
    module.exports = (config, userScript) => {
      const ensureClasses = () => {
        try {
          const targets = [document.documentElement, document.body, document.getElementById('app-mount')];
          for (const el of targets) {
            if (el) {
              if (!el.classList.contains('visual-refresh')) el.classList.add('visual-refresh');
              if (!el.classList.contains('theme-dark')) el.classList.add('theme-dark');
              el.setAttribute('data-theme', 'dark');
            }
          }
        } catch (_) {}
      };
      ensureClasses();
      if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', ensureClasses);
      }
      window.addEventListener('load', ensureClasses);
    };
    EOF

        # Write package.json with version 999.999.999 to prevent Ferdium recipe auto-updater from overwriting it
        cat << 'EOF' > "$discord_dir/package.json"
    {
      "id": "discord",
      "name": "Discord",
      "version": "999.999.999",
      "license": "MIT",
      "config": {
        "serviceURL": "https://discord.com/app",
        "hasNotificationSound": true,
        "hasIndirectMessages": true
      },
      "defaultIcon": "https://cdn.jsdelivr.net/gh/ferdium/ferdium-recipes@main/recipes/discord/icon.svg"
    }
    EOF

        # 2. Setup Gmail recipe with persistent Catppuccin theme & version pinning
        gmail_dir="$recipes_dir/gmail"
        if [ -d "$gmail_dir" ]; then
          cp -f "${gmailDarkmodeCss}" "$gmail_dir/darkmode.css"
          cp -f "${gmailDarkmodeCss}" "$gmail_dir/service.css"
          sed -i 's/"version": "[^"]*"/"version": "999.999.999"/' "$gmail_dir/package.json"
        fi

        # 3. Setup WhatsApp recipe with persistent Catppuccin theme & version pinning.
        # The stock darkmode.css is an outdated Franz-era stylesheet that no longer
        # matches web.whatsapp.com, and the recipe auto-updater wipes custom files.
        whatsapp_dir="$recipes_dir/whatsapp"
        if [ -d "$whatsapp_dir" ]; then
          cp -f "${whatsappDarkmodeCss}" "$whatsapp_dir/darkmode.css"
          cp -f "${whatsappDarkmodeCss}" "$whatsapp_dir/service.css"

          # Pin the version so the auto-updater stops overwriting the theme.
          # NOTE: this also freezes webview.js badge-selector updates; unpin
          # (delete the dir, restart Ferdium) if unread badges ever go stale.\
          sed -i 's/"version": "[^"]*"/"version": "999.999.999"/' "$whatsapp_dir/package.json"
        fi

        # 4. Setup Proton Mail recipe with Catppuccin theme & version pinning
        proton_dir="$recipes_dir/proton-mail"
        if [ -d "$proton_dir" ]; then
          cp -f "${protonMailDarkmodeCss}" "$proton_dir/darkmode.css"
          cp -f "${protonMailDarkmodeCss}" "$proton_dir/service.css"
          sed -i 's/"version": "[^"]*"/"version": "999.999.999"/' "$proton_dir/package.json"
        fi

        # 5. Setup Instagram Direct Messages recipe with Catppuccin theme & version pinning
        instagram_dir="$recipes_dir/instagram-direct-messages"
        if [ -d "$instagram_dir" ]; then
          cp -f "${instagramDarkmodeCss}" "$instagram_dir/darkmode.css"
          cp -f "${instagramDarkmodeCss}" "$instagram_dir/service.css"
          sed -i 's/"version": "[^"]*"/"version": "999.999.999"/' "$instagram_dir/package.json"
        fi

        # 6. Setup Messenger recipe with fixed User-Agent, call link handling & version pinning
        messenger_dir="$recipes_dir/messenger"
        if [ -d "$messenger_dir" ]; then
          cp -f "${messengerIndexJs}" "$messenger_dir/index.js"
          cp -f "${messengerWebviewJs}" "$messenger_dir/webview.js"
          sed -i 's/"version": "[^"]*"/"version": "999.999.999"/' "$messenger_dir/package.json"
        fi

        # 7. Setup Facebook recipe with fixed User-Agent & version pinning
        fb_dir="$recipes_dir/facebook"
        if [ -d "$fb_dir" ]; then
          cp -f "${facebookIndexJs}" "$fb_dir/index.js"
          sed -i 's/"version": "[^"]*"/"version": "999.999.999"/' "$fb_dir/package.json"
        fi

        # 8. Pin the theme settings Ferdium keeps in its own JSON, which nothing
        # else in this config touches. A fresh profile (the dell) comes up with
        # universalDarkMode on, adaptableDarkMode on, no grayscale and the stock
        # purple accent, so the Catppuccin CSS lands on a UI that is still asking
        # for light mode and tinting the ribbon #7367F0. Merged key by key rather
        # than written wholesale: Ferdium owns this file and rewrites it whenever
        # a setting is toggled in the UI, so replacing it would drop every other
        # preference it has accumulated.
        settings="$HOME/.config/Ferdium/config/settings.json"
        if [ -f "$settings" ]; then
          ${jq} '
            .darkMode = true
            | .universalDarkMode = false
            | .adaptableDarkMode = false
            | .accentColor = "#89b4fa"
            | .progressbarAccentColor = "#89b4fa"
            | .useGrayscaleServices = true
            | .grayscaleServicesDim = 50
            | .useSelfSignedCertificates = true
            | .webRTCIPHandlingPolicy = "default_public_and_private_interfaces"
          ' "$settings" > "$settings.tmp" && mv "$settings.tmp" "$settings"
        fi
  '';
}
