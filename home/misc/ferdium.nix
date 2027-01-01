{
  config,
  fleet,
  lib,
  look,
  pkgs,
  ...
}: let
  jq = "${pkgs.jq}/bin/jq";
  catppuccin = fleet.theme == "catppuccin-mocha";
  # The styles are Catppuccin ports, other themes swap the colors.
  recolored = import ../../theme/catppuccin-recolor.nix {
    inherit lib pkgs look;
    colors = config.lib.stylix.colors.withHashtag;
  };
  recolor = file:
    if catppuccin
    then file
    else recolored.file file;
  accent =
    if catppuccin
    then "#89b4fa"
    else config.lib.stylix.colors.withHashtag.base0D;

  # Ferdium has no theme setting beyond the accent, so its own dark colors are
  # replaced inside the package.
  ferdium =
    if catppuccin
    then pkgs.ferdium
    else
      pkgs.ferdium.overrideAttrs (old: let
        p = recolored.palette;
        rgb = hex: lib.concatMapStringsSep "," (at: toString (lib.fromHexString (builtins.substring at 2 hex))) [1 3 5];
        grays = {
          "#1A1A1A" = look.shell;
          "#1E1E1E" = p.base;
          "#373a3c" = p.surface0;
          "#2D2F31" = look.shell;
          "#383A3B" = p.surface0;
          "#47494B" = p.surface1;
          "#515355" = p.surface2;
          "#8a8b8b" = p.overlay2;
          "#CED0D1" = p.subtext1;
        };
        replacements = builtins.toFile "ferdium-colors.json" (builtins.toJSON {
          "themes/legacy/index.js" = lib.mapAttrsToList (from: to: [from to]) grays;
          "themes/default/index.js" = [["#d9534f" p.red] ["#FF9F00" p.yellow]];
          "styles/main.css" =
            [
              [
                ".theme__dark .franz-form__button{background:rgb(114,102,240);color:rgb(255,255,255)}"
                ".theme__dark .franz-form__button{background:${accent};color:${look.shell}}"
              ]
              [".theme__dark .app{background:#272727}" ".theme__dark .app{background:${look.shell}}"]
              ["rgb(45, 47, 49)" look.shell]
              ["rgb(114,102,240)" accent]
              ["rgb(36.3130252101%,30.8928571429%,93.224789916%)" p.yellow]
              ["rgb(53.0987394958%,49.1071428571%,95.0105042017%)" p.yellow]
              ["rgb(12.859824781%,13.431372549%,14.0029203171%)" p.surface0]
              ["rgb(217,83,79)" p.red]
              ["rgb(255,159,0)" p.yellow]
            ]
            ++ lib.mapAttrsToList (from: to: ["rgba(${rgb from}," "rgba(${rgb to},"]) {"#1A1A1A" = look.shell;}
            ++ lib.mapAttrsToList (from: to: ["rgb(${rgb from})" to]) (removeAttrs grays ["#1A1A1A" "#373a3c"]);
        });
      in {
        postFixup =
          old.postFixup
          + ''
            python3 ${../../system/core/ferdium-patch-asar.py} "$out/opt/Ferdium/resources/app.asar" ${replacements}
          '';
      });

  discordDarkmodeCss =
    if catppuccin
    then ./ferdium-discord-darkmode.css
    else import ./discord-css.nix {inherit lib pkgs recolored;};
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
  home.packages = [ferdium];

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

        ${lib.optionalString (!catppuccin) ''
      for service in messenger facebook; do
        if [ -d "$recipes_dir/$service" ]; then
          cp -f "${recolored.template ./facebook-recolor.css}" "$recipes_dir/$service/service.css"
          cp -f "${recolored.template ./facebook-recolor.css}" "$recipes_dir/$service/darkmode.css"
        fi
      done
    ''}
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
            | .automaticUpdates = false
            | .universalDarkMode = false
            | .adaptableDarkMode = false
            | .accentColor = "${accent}"
            | .progressbarAccentColor = "${accent}"
            | .useGrayscaleServices = true
            | .grayscaleServicesDim = 50
            | .useSelfSignedCertificates = true
            | .webRTCIPHandlingPolicy = "default_public_and_private_interfaces"
          ' "$settings" > "$settings.tmp" && mv "$settings.tmp" "$settings"
        fi
  '';
}
