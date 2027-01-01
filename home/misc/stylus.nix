{
  config,
  pkgs,
  lib,
  fleet,
  look,
  ...
}: let
  catppuccin = fleet.theme == "catppuccin-mocha";
  # Preset mirroring https://catppuccin-userstyles-customizer.uncenter.dev/
  # with Light Flavor = mocha, Dark Flavor = mocha, Accent = blue.
  # Applied to the export bundle below (catppuccin-userstyles.json from import (2).json).
  # To pull newer upstream styles, run `update-userstyles`.
  userstylesPreset = {
    lightFlavor = "mocha";
    darkFlavor = "mocha";
    accentColor = "blue";
  };

  # Pinned Catppuccin userstyles export (from $HOME/download/import (2).json)
  userstylesExport = ./catppuccin-userstyles.json;

  stylusArchive = pkgs.fetchurl {
    url = "https://github.com/openstyles/stylus/releases/download/v2.4.5/stylus-chrome-mv3-v2.4.5-id.zip";
    hash = "sha256-j1A1Vz2DhLzZraay8N7A0fSRYWiWxEFMFumHaM/tk18=";
  };

  gmailProtonComplement = ./gmail-catppuccin.user.less;
  ferdiumCatppuccin = ./ferdium-catppuccin.user.less;

  discordCss = pkgs.fetchurl {
    url = "https://catppuccin.github.io/discord/dist/catppuccin-mocha-blue.theme.css";
    hash = "sha256-KVv9vfqI+WADn3w4yE1eNsmtm7PQq9ugKiSL3EOLheI=";
  };

  catppuccinMochaBlue =
    pkgs.runCommand "catppuccin-mocha-blue-stylus.json" {
      nativeBuildInputs = [pkgs.python3];
      inherit (userstylesPreset) lightFlavor darkFlavor accentColor;
    } ''
            python3 - "${userstylesExport}" "$out" <<'EOF'
      import json, os, re, sys

      lightFlavor = os.environ["lightFlavor"]
      darkFlavor = os.environ["darkFlavor"]
      accentColor = os.environ["accentColor"]

      with open(sys.argv[1], "r", encoding="utf-8") as f:
          data = json.load(f)

      data[0]["settings"]["updateInterval"] = 24
      data[0]["settings"]["updateOnlyEnabled"] = False
      data[0]["settings"]["patchCsp"] = True

      for item in data:
          vars = item.get("usercssData", {}).get("vars", {})
          if "lightFlavor" in vars:
              vars["lightFlavor"]["value"] = lightFlavor
          if "darkFlavor" in vars:
              vars["darkFlavor"]["value"] = darkFlavor
          if "accentColor" in vars:
              vars["accentColor"]["value"] = accentColor

          if item.get("name") == "Chess.com Catppuccin":
              src = item["sourceCode"]
              pattern = r"\s*\.light-mode\s*\{[^}]*\}\s*\.dark-mode\s*\{[^}]*\}"
              replacement = """\n  :root,\n  :root.dark-mode,\n  :root.light-mode,\n  html,\n  .dark-mode,\n  .light-mode {\n    #catppuccin(@darkFlavor);\n  }"""
              src, count = re.subn(pattern, replacement, src, count=1)
              assert count == 1, "Chess.com flavor-forcing patch no longer matches upstream"
              src = src.replace("\n    body {\n      --theme-background-color:", "\n    &, body {\n      --theme-background-color:")
              item["sourceCode"] = src
              item["updateUrl"] = ""
              item["updatable"] = False

      with open(sys.argv[2], "w", encoding="utf-8") as f:
          json.dump(data, f)
      EOF
    '';

  # Other looks: the same styles with their own palette.
  recolored = import ../../theme/catppuccin-recolor.nix {
    inherit lib pkgs look;
    colors = config.lib.stylix.colors.withHashtag;
  };
  userstylesLibrary = pkgs.fetchurl {
    url = "https://userstyles.catppuccin.com/lib/std/v1.less";
    hash = "sha256-XK9Oqan7Kz81DNyE3+ryl5sPi/OpvV+EkgL7WuLoGfM=";
  };
  recoloredUserstyles =
    pkgs.runCommand "${fleet.theme}-userstyles.json" {
      nativeBuildInputs = [pkgs.python3];
      palette = builtins.toJSON recolored.palette;
      passAsFile = ["palette"];
    } ''
      python3 ${./userstyles-recolor.py} ${catppuccinMochaBlue} ${userstylesLibrary} "$palettePath" peach "$out"
    '';
  userCss = name: domain: css: let
    title = "${name} (${fleet.theme})";
    header = pkgs.writeText "header" ''
      /* ==UserStyle==
      @name           ${title}
      @namespace      nix/${domain}
      @version        1.0.0
      @preprocessor   default
      ==/UserStyle== */
      @-moz-document domain("${domain}") {
    '';
  in
    pkgs.runCommand "${domain}.json" {nativeBuildInputs = [pkgs.jq];} ''
      { cat ${header} ${css}; echo "}"; } > style.css
      jq -n --rawfile source style.css '{
        name: "${title}",
        enabled: true,
        sourceCode: $source,
        usercssData: {name: "${title}", namespace: "nix/${domain}", version: "1.0.0", vars: {}}
      }' > "$out"
    '';
  recoloredCustomUserstyles = pkgs.runCommand "${fleet.theme}-custom-userstyles.json" {nativeBuildInputs = [pkgs.jq];} ''
    jq -s . \
      ${userCss "Discord" "discord.com" (recolored.file ./ferdium-discord-darkmode.css)} \
      ${userCss "YouTube" "youtube.com" (recolored.template ./youtube-recolor.css)} \
      ${userCss "Facebook" "facebook.com" (recolored.template ./facebook-recolor.css)} \
      ${userCss "Messenger" "messenger.com" (recolored.template ./facebook-recolor.css)} > "$out"
  '';

  userstyles =
    if catppuccin
    then catppuccinMochaBlue
    else recoloredUserstyles;
  extraUserstyles =
    if catppuccin
    then customUserstyles
    else recoloredCustomUserstyles;

  customUserstyles = pkgs.runCommand "custom-catppuccin-userstyles.json" {nativeBuildInputs = [pkgs.jq];} ''
        # Wrap Discord CSS in a UserCSS shell via file ops (avoids ARG_MAX overflow)
        discord_usercss=$(mktemp)
        cat > "$discord_usercss" <<'HEADER'
    /* ==UserStyle==
    @name           Discord Catppuccin (Mocha Blue)
    @namespace      github.com/catppuccin/discord
    @version        2026.09.15
    @description    Soothing pastel theme for Discord
    @author         Catppuccin
    @license        MIT
    @preprocessor   stylus
    ==/UserStyle== */

    @-moz-document regexp("https?://(canary\\.|ptb\\.|)discord.com/.*") {
    HEADER
        cat ${discordCss} >> "$discord_usercss"
        echo "}" >> "$discord_usercss"

        jq -n \
          --rawfile gmail ${gmailProtonComplement} \
          --rawfile ferdium ${ferdiumCatppuccin} \
          --rawfile discord "$discord_usercss" \
          '[
            {
              "name": "Gmail Catppuccin Proton Complement",
              "enabled": true,
              "updateUrl": "nix://gmail-catppuccin-proton-complement",
              "usercssData": {
                "vars": {
                  "lightFlavor": { "default": "latte", "value": "mocha" },
                  "darkFlavor": { "default": "mocha", "value": "mocha" },
                  "accentColor": { "default": "mauve", "value": "blue" }
                }
              },
              "sections": [{
                "code": $gmail,
                "default": true,
                "domains": ["mail.google.com"],
                "exclusionRules": [],
                "include": ["https://mail.google.com/*"],
                "name": "Gmail Catppuccin Proton Complement"
              }]
            },
            {
              "name": "Ferdium Catppuccin",
              "enabled": true,
              "updateUrl": "nix://ferdium-catppuccin",
              "usercssData": {
                "vars": {
                  "lightFlavor": { "default": "latte", "value": "mocha" },
                  "darkFlavor": { "default": "mocha", "value": "mocha" },
                  "accentColor": { "default": "mauve", "value": "blue" }
                }
              },
              "sections": [{
                "code": $ferdium,
                "default": true,
                "domains": [],
                "exclusionRules": [],
                "include": ["ferdium://*", "https://app.ferdium.org/*"],
                "name": "Ferdium Catppuccin"
              }]
            },
            {
              "name": "Discord Catppuccin (Mocha Blue)",
              "enabled": true,
              "updateUrl": "nix://discord-catppuccin-mocha-blue",
              "usercssData": {
                "vars": {
                  "theme": { "default": "mocha", "value": "mocha" },
                  "accent": { "default": "blue", "value": "blue" }
                }
              },
              "sections": [{
                "code": $discord,
                "default": true,
                "domains": [],
                "exclusionRules": [],
                "include": ["https://discord.com/*", "https://canary.discord.com/*", "https://ptb.discord.com/*"],
                "name": "Discord Catppuccin (Mocha Blue)"
              }]
            }
          ]' > "$out"
  '';

  stylusSeed = pkgs.replaceVars ./stylus-seed.js {
    # Styles are imported again when this changes.
    seedVersion =
      if catppuccin
      then "catppuccin-userstyles-2027-01-01"
      else baseNameOf (builtins.unsafeDiscardStringContext "${userstyles}-${baseNameOf extraUserstyles}");
  };

  stylusExtension =
    pkgs.runCommand "stylus-2.4.5-catppuccin-mocha-blue" {
      nativeBuildInputs = [pkgs.unzip];
    } ''
      mkdir -p "$out"
      unzip -q ${stylusArchive} -d "$out"
      install -m 0444 ${userstyles} "$out/catppuccin-mocha-blue.json"
      install -m 0444 ${extraUserstyles} "$out/custom-userstyles.json"
      install -m 0444 ${stylusSeed} "$out/nix-seed.js"
      chmod u+w "$out/sw.js" "$out/js/worker.js"
      sed -i 's/then(code)/then(() => code)/g' "$out/js/worker.js"
      sed -i '$a importScripts("nix-seed.js");' "$out/sw.js"
      # Chromium keeps an extension's cached service worker scripts until it
      # re-registers the worker (on a version change) with a different script
      # URL. Both change whenever the seed or the bundles change.
      seedId=$(cat "$out/sw.js" "$out/nix-seed.js" "$out/catppuccin-mocha-blue.json" "$out/custom-userstyles.json" | sha256sum | cut -c1-4)
      seedId=$((16#$seedId))
      chmod u+w "$out/manifest.json" "$out/js/common.js" "$out/js/offscreen.js"
      mv "$out/sw.js" "$out/sw-$seedId.js"
      substituteInPlace "$out/manifest.json" \
        --replace-fail '"version": "2.4.5"' "\"version\": \"2.4.5.$seedId\"" \
        --replace-fail '"service_worker": "sw.js"' "\"service_worker\": \"sw-$seedId.js\""
      substituteInPlace "$out/js/common.js" --replace-fail 'swPath = "/sw.js"' "swPath = \"/sw-$seedId.js\""
      substituteInPlace "$out/js/offscreen.js" --replace-fail 'request("/sw.js"' "request(\"/sw-$seedId.js\""
    '';

  # The T3 Gate blocker is loaded the same way Stylus is: unpacked, at startup,
  # from the store. It talks to the local t3-gate on 127.0.0.1.
  t3GateExtension = pkgs.callPackage ../../apps/t3-gate/extension.nix {};

  # Chromium keeps VA-API off on Linux unless asked. On the laptop the CPU
  # is the bottleneck, so decode video on the iGPU (driver in hosts/dell).
  vaapiFlags = lib.optionals fleet.laptop [
    "--enable-features=AcceleratedVideoDecodeLinuxGL,AcceleratedVideoDecodeLinuxZeroCopyGL"
  ];

  browserExtensions = [stylusExtension t3GateExtension];

  ardia = pkgs.callPackage ../../apps/ardia/package.nix {
    release = lib.importJSON (
      if fleet.ardiaChannel == "nightly"
      then ../../apps/ardia/nightly.json
      else ../../apps/ardia/release.json
    );
    extraFlags =
      [
        "--password-store=basic"
        "--load-extension=${lib.concatStringsSep "," browserExtensions}"
      ]
      ++ vaapiFlags;
    ozonePlatform =
      if fleet.x11Electron
      then "x11"
      else null;
  };
in {
  home.packages = [ardia];

  xdg.dataFile = lib.mkIf catppuccin {
    "stylus/catppuccin-mocha-blue.json".source = catppuccinMochaBlue;
    "stylus/custom-catppuccin-userstyles.json".source = customUserstyles;
  };
}
