{
  config,
  fleet,
  lib,
  look,
  pkgs,
  ...
}: let
  isCatppuccin = fleet.theme == "catppuccin-mocha";
  colors = config.lib.stylix.colors.withHashtag;
  obsidianWrapped = pkgs.symlinkJoin {
    name = "obsidian-wrapped";
    paths = [pkgs.obsidian];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      wrapProgram $out/bin/obsidian \
        --set ELECTRON_OVERRIDE_DIST_PATH ${pkgs.obsidian}/lib/obsidian/resources
    '';
  };

  catppuccin = pkgs.fetchFromGitHub {
    owner = "catppuccin";
    repo = "obsidian";
    rev = "7ebbd577464d6ef8a18cb02811983bee623f30d6";
    hash = "sha256-9IwQsXFf63/R27xazFKzkVhPSgTnlYtNzb9uUY3WRa8=";
  };

  vault = "Nextcloud/Notes/.obsidian";
in {
  home.packages = [obsidianWrapped];

  home.file =
    {
      # Nextcloud skips .obsidian (see nextcloud-sync-exclude.lst), so these
      # links stay on each device and never reach the server or the phone.
      ".config/Nextcloud/sync-exclude.lst" = {
        source = ./nextcloud-sync-exclude.lst;
        force = true;
      };

      "${vault}/appearance.json" = {
        text = builtins.toJSON ({
            theme = "obsidian";
            interfaceFontFamily = "Lexend";
            textFontFamily = "Lexend";
            monospaceFontFamily = "Maple Mono NF";
          }
          // (
            if isCatppuccin
            then {
              cssTheme = "Catppuccin";
              enabledCssSnippets = ["catppuccin-blue"];
              accentColor = "#89b4fa";
            }
            else {
              cssTheme = "";
              enabledCssSnippets = ["stylix"];
              accentColor = colors.base0D;
            }
          ));
        force = true;
      };

      ".config/obsidian/obsidian.json" = {
        text = builtins.toJSON {
          vaults = {
            "a1dd4927315f80b0" = {
              path = "${config.home.homeDirectory}/Nextcloud/Notes";
              ts = 1769436944861;
              open = true;
            };
          };
        };
        force = true;
      };

      ".config/obsidian/Preferences" = {
        text = builtins.toJSON {
          browser = {
            enable_spellchecking = true;
          };
          migrated_user_scripts_toggle = true;
          partition = {
            per_host_zoom_levels = {
              "15446275347784660674" = {};
            };
          };
          spellcheck = {
            dictionaries = ["en-US" "pl"];
            dictionary = "";
          };
        };
        force = true;
      };
    }
    // lib.optionalAttrs (!isCatppuccin) {
      "${vault}/snippets/stylix.css".text = with colors; ''
        .theme-dark {
          --background-primary: ${base00};
          --background-primary-alt: ${base01};
          --background-secondary: ${look.shell};
          --background-secondary-alt: ${look.shell};
          --background-modifier-border: ${base02};
          --background-modifier-border-hover: ${base03};
          --background-modifier-hover: ${base01};
          --background-modifier-active-hover: ${base02};
          --background-modifier-form-field: ${base01};
          --titlebar-background: ${look.shell};
          --titlebar-background-focused: ${look.shell};
          --tab-container-background: ${look.shell};
          --divider-color: transparent;
          --tab-outline-color: transparent;
          --text-normal: ${base05};
          --text-muted: ${base04};
          --text-faint: ${base03};
          --text-on-accent: ${base00};
          --text-selection: color-mix(in srgb, ${base0D} 28%, transparent);
          --text-highlight-bg: color-mix(in srgb, ${base0A} 30%, transparent);
          --interactive-accent: ${base0D};
          --interactive-accent-hover: ${base0A};
          --text-accent: ${base0D};
          --text-accent-hover: ${base0A};
          --link-color: ${base0D};
          --link-external-color: ${base09};
          --h1-color: ${base06};
          --h2-color: ${base0D};
          --h3-color: ${base0A};
          --h4-color: ${base0C};
          --code-background: ${base01};
          --code-normal: ${base05};
          --color-red: ${base08};
          --color-orange: ${base0D};
          --color-yellow: ${base0A};
          --color-green: ${base0B};
          --color-cyan: ${base0C};
          --color-blue: ${base09};
          --color-purple: ${base0E};
          --radius-s: 8px;
          --radius-m: 12px;
          --radius-l: 16px;
        }
      '';
    }
    // lib.optionalAttrs isCatppuccin {
      "${vault}/themes/Catppuccin/theme.css" = {
        source = "${catppuccin}/theme.css";
        force = true;
      };
      "${vault}/themes/Catppuccin/manifest.json" = {
        source = "${catppuccin}/manifest.json";
        force = true;
      };

      # The theme only picks an accent through the Style Settings plugin.
      "${vault}/snippets/catppuccin-blue.css".text = ''
        body.theme-dark,
        body.theme-light {
          --ctp-accent: var(--ctp-blue);
          --accent-h: 217;
          --accent-s: 92%;
          --accent-l: 76%;
        }
      '';
    };
}
