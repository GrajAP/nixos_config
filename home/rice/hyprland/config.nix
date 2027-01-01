{
  lib,
  config,
  displayScale,
  fleet,
  lean,
  ...
}: let
  # Blur and shadows cost battery and frame time on a weak GPU.
  inherit (fleet) laptop;
  inherit (fleet.monitors) primary side;
  sideOutputs = lib.filter (output: output != null) [side fleet.monitors.sideFallback];
in {
  wayland.windowManager.hyprland = {
    enable = true;
    # Hyprland 0.56 requires hyprland.lua: `hyprctl reload` records
    # "cannot open hyprland.lua" when only legacy hyprland.conf exists.
    configType = "lua";
    settings = {
      # Autostart (was exec-once). The module adds no startup hook because
      # systemd.enable is false (see default.nix), so include everything here.
      on = {
        _args = [
          "hyprland.start"
          (lib.generators.mkLuaInline ''
            function()
              hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
              hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
              ${lib.optionalString (!laptop) ''hl.exec_cmd("brightnessctl set 100%")''}
              ${lib.optionalString config.programs.foot.server.enable ''hl.exec_cmd("foot --server")''}
            end
          '')
        ];
      };
      env = [
        {
          _args = [
            "XCURSOR_THEME"
            config.home.pointerCursor.name
          ];
        }
        {
          _args = [
            "XCURSOR_SIZE"
            "24"
          ];
        }
        {
          _args = [
            "HYPRCURSOR_THEME"
            config.home.pointerCursor.name
          ];
        }
        {
          _args = [
            "HYPRCURSOR_SIZE"
            "24"
          ];
        }
      ];
      # Touchpad: up and down follow the workspace animation, left and right go
      # through the columns. Four fingers sideways also change the workspace.
      gesture = [
        {
          fingers = 3;
          direction = "vertical";
          action = "workspace";
        }
        {
          fingers = 3;
          direction = "horizontal";
          action = "scroll_move";
        }
        {
          fingers = 4;
          direction = "horizontal";
          action = "workspace";
        }
      ];
      # Plain config values live under `config` and render as hl.config({...}).
      # (Stylix appends its own colors there automatically.)
      config = {
        general = {
          gaps_in = 3;
          gaps_out = 3;
          border_size = 2;
          layout = "scrolling";
        };
        decoration = {
          rounding = 12;
          shadow = lib.mkIf laptop {enabled = false;};
          blur = {
            enabled = !laptop;
            size = 3;
            passes = 3;
            ignore_opacity = false;
            new_optimizations = true;
            xray = true;
            contrast = 0.78;
            brightness = 0.86;
          };
        };
        input = {
          kb_layout = "pl";
          # Kanata turns Caps Lock into Esc/Ctrl. Without it the key would be dead.
          kb_options =
            if lean
            then "caps:escape"
            else "caps:none";
        };
        xwayland = {
          force_zero_scaling = true;
        };
        cursor = {
          zoom_rigid = false;
        };
        misc = {
          disable_splash_rendering = true;
          force_default_wallpaper = 0;
          disable_hyprland_logo = true;
          mouse_move_enables_dpms = true;
          key_press_enables_dpms = true;
          disable_autoreload = true;
        };
        animations = {
          enabled = true;
        };
      };
      curve = [
        {
          _args = [
            "nativeOut"
            {
              type = "bezier";
              points = [
                [
                  0.16
                  1
                ]
                [
                  0.3
                  1
                ]
              ];
            }
          ];
        }
        {
          _args = [
            "nativeIn"
            {
              type = "bezier";
              points = [
                [
                  0.32
                  0
                ]
                [
                  0.67
                  0
                ]
              ];
            }
          ];
        }
        {
          _args = [
            "nativePanel"
            {
              type = "bezier";
              points = [
                [
                  0.22
                  1
                ]
                [
                  0.36
                  1
                ]
              ];
            }
          ];
        }
        {
          _args = [
            "softOvershoot"
            {
              type = "bezier";
              points = [
                [
                  0.34
                  1.18
                ]
                [
                  0.64
                  1
                ]
              ];
            }
          ];
        }
      ];
      animation = [
        {
          leaf = "windows";
          enabled = true;
          speed = 4;
          bezier = "nativePanel";
          style = "popin 88%";
        }
        {
          leaf = "windowsOut";
          enabled = true;
          speed = 3;
          bezier = "nativeIn";
          style = "popin 92%";
        }
        {
          leaf = "border";
          enabled = true;
          speed = 8;
          bezier = "nativeOut";
        }
        {
          leaf = "fade";
          enabled = true;
          speed = 7;
          bezier = "nativeOut";
        }
        {
          leaf = "fadeDim";
          enabled = true;
          speed = 7;
          bezier = "nativeOut";
        }
        {
          leaf = "workspaces";
          enabled = true;
          speed = 4;
          bezier = "nativePanel";
          style = "slidevert";
        }
        {
          leaf = "specialWorkspace";
          enabled = true;
          speed = 4;
          bezier = "softOvershoot";
          style = "slidevert";
        }
      ];
      monitor =
        lib.optional (primary != null) {
          output = primary;
          mode = "2560x1440@144";
          position = "0x0";
          scale = 1;
        }
        ++ lib.optionals (side != null) [
          {
            output = side;
            mode = "2560x1440@144";
            position = "-1440x0";
            scale = 1;
            transform = 1;
          }
          {
            output = side;
            reserved = {
              top = 0;
              bottom = 955;
              left = 0;
              right = 0;
            };
          }
        ]
        ++ [
          # Catch-all for outputs without a rule above, like a laptop panel. Last,
          # so an explicit rule always wins.
          {
            output = "";
            mode = "preferred";
            # Nix's `/` is integer division on two ints, so 125 / 100 silently
            # yields 1. The 100.0 forces a float.
            scale = displayScale / 100.0;
          }
        ];
      workspace_rule =
        lib.optionals (primary != null) (map (workspace:
            {
              inherit workspace;
              monitor = primary;
            }
            // lib.optionalAttrs (workspace == "1") {default = true;})
          ["1" "2" "3" "4" "5"])
        ++ map (output: {
          workspace = "m[${output}]";
          layout_opts.direction = "down";
        })
        sideOutputs
        ++ lib.optional (primary != null) {
          workspace = "m[${primary}]";
          layout_opts.direction = "right";
        };
      # NOTE: hyprlang `windowgroup` lines have no Lua equivalent for named
      # auto-groups. Windows still auto-move to the special workspaces via
      # the rules below; only tab-grouping was dropped.
      # NOTE: the old `plugin { settings ... }` block is dropped: no plugin
      # is loaded (plugins = []), so those scrolling keys were inert.
      window_rule = [
        {
          match = {
            class = "signal";
          };
          workspace = "special:social";
        }
        {
          match = {
            class =
              if lean
              then "vesktop"
              else "Ferdium";
          };
          workspace = "special:social";
        }
        {
          match = {
            class = "t3code";
          };
          workspace = "1";
        }
        {
          match = {
            class = "com.t3tools.T3Code";
          };
          workspace = "1";
        }
        {
          match = {
            class = "ardia";
          };
          workspace = "2";
        }
        {
          match = {
            class = "obs";
          };
          workspace = "special:obs";
        }
        {
          match = {
            class = "OBS";
          };
          workspace = "special:obs";
        }
        {
          match = {
            class = "com.obsproject.Studio";
          };
          workspace = "special:obs";
        }
        {
          match = {
            class = "Spotify";
          };
          workspace = "special:tools";
        }
        {
          match = {
            class = "spotify";
          };
          workspace = "special:tools";
        }
        {
          match = {
            class = "obsidian";
          };
          workspace = "special:tools";
        }
        {
          match = {
            class = "Obsidian";
          };
          workspace = "special:tools";
        }
        {
          match = {
            class = "guitarix";
          };
          fullscreen = true;
        }
        {
          match = {
            class = "Guitarix";
          };
          fullscreen = true;
        }
        {
          match = {
            title = "^deadlocked_overlay$";
          };
          no_blur = true;
        }
      ];
      # Monitor config for dual displays
    };
  };
}
