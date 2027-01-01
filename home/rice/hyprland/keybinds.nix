{
  config,
  lib,
  ipc,
  lean,
}: let
  mod = "ALT";
  modshift = "${mod} SHIFT";

  binding = mode: category: combo: dispatcher: description: {
    inherit mode category combo dispatcher description;
  };

  workspaces = builtins.concatLists (builtins.genList (
      x: let
        ws = let
          c = (x + 1) / 10;
        in
          toString (x + 1 - (c * 10));
        number = toString (x + 1);
      in [
        (binding "bind" "Workspaces" "${mod}, ${ws}" "workspace, ${number}" "Switch to workspace ${number}")
        (binding "bind" "Workspaces" "${mod} SHIFT, ${ws}" "movetoworkspace, ${number}" "Move active window to workspace ${number}")
      ]
    )
    10);

  entries =
    [
      # herdr-launch, not the inline sequence this replaced: a `herdr server`
      # left running from before a rebuild speaks an older protocol than the
      # new client, every herdr command fails, and the terminal never opens.
      # The script stops a stale-but-running server and starts a fresh one.
      (binding "bind" "Launchers" "${mod}, RETURN" ''exec, foot${lib.optionalString config.programs.foot.server.enable "client"} -e herdr-launch'' "Open terminal")
      (binding "bind" "Launchers" "${mod}, SPACE" "global, quickshell:launcher" "Toggle application launcher")
      # Full path: Ardia installs its command-line tool as ~/.local/bin/ardia,
      # which comes first in PATH and only prints its help.
      (binding "bind" "Launchers" "${mod}, F" "exec, ${config.home.profileDirectory}/bin/ardia" "Open Ardia browser")
      (
        if lean
        then binding "bind" "Launchers" "${mod}, D" "exec, vesktop" "Open Discord"
        else binding "bind" "Launchers" "${mod}, D" "exec, ferdium" "Open Ferdium"
      )
      (binding "bind" "Launchers" "${mod}, E" "exec, nemo" "Open file manager")
      (binding "bind" "Launchers" "${mod}, S" "exec, signal-desktop" "Open Signal")
      (binding "bind" "Launchers" "${mod}, PERIOD" "exec, emote" "Open emoji picker")

      (binding "bind" "Windows" "${mod}, C" "killactive" "Close active window")
      (binding "bind" "Windows" "${mod}, V" "togglefloating" "Toggle floating")
      (binding "bind" "Windows" "${mod}, F11" "fullscreen" "Toggle fullscreen")
      (binding "bind" "Windows" "${modshift}, H" "movewindow, l" "Move window left")
      (binding "bind" "Windows" "${modshift}, J" "movetoworkspace, +1" "Move window to next workspace")
      (binding "bind" "Windows" "${modshift}, K" "movetoworkspace, -1" "Move window to previous workspace")
      (binding "bind" "Windows" "${modshift}, L" "movewindow, r" "Move window right")
      (binding "binde" "Windows" "${mod}, H" "movefocus, l" "Focus left")
      (binding "binde" "Windows" "${mod}, J" "movefocus, d" "Focus down")
      (binding "binde" "Windows" "${mod}, K" "movefocus, u" "Focus up")
      (binding "binde" "Windows" "${mod}, L" "movefocus, r" "Focus right")
      (binding "binde" "Windows" "${mod} Control_L, H" "resizeactive, -80 0" "Resize window narrower")
      (binding "binde" "Windows" "${mod} Control_L, J" "resizeactive, 0 80" "Resize window taller")
      (binding "binde" "Windows" "${mod} Control_L, K" "resizeactive, 0 -80" "Resize window shorter")
      (binding "binde" "Windows" "${mod} Control_L, L" "resizeactive, 80 0" "Resize window wider")
      (binding "bindm" "Windows" "${mod}, mouse:272" "movewindow" "Drag window")
      (binding "bindm" "Windows" "${mod}, mouse:273" "resizewindow" "Resize window with mouse")

      (binding "bind" "Special workspaces" "${mod}, A" "exec, toggle-special-workspace social" "Toggle social special workspace")
      (binding "bind" "Special workspaces" "${modshift}, A" "exec, move-special-workspace social" "Move window to social special workspace")
      (binding "bind" "Special workspaces" "${mod}, W" "exec, toggle-special-workspace tools" "Toggle tools special workspace")
      (binding "bind" "Special workspaces" "${modshift}, W" "exec, move-special-workspace tools" "Move window to tools special workspace")
      (binding "bind" "Special workspaces" "${mod}, M" "exec, launch-obsidian-tools" "Open Obsidian notes")
      (binding "bind" "Special workspaces" "${mod}, Z" "exec, toggle-special-workspace scratchpad" "Toggle scratchpad")
      (binding "bind" "Special workspaces" "${modshift}, Z" "exec, move-special-workspace scratchpad" "Move window to scratchpad")
      (binding "bind" "Special workspaces" "${mod}, O" "exec, toggle-obs-special" "Toggle OBS special workspace")
      (binding "bind" "Special workspaces" "${modshift}, O" "exec, move-special-workspace obs" "Move window to OBS special workspace")

      (binding "bind" "Quickshell" "${mod}, SLASH" "global, quickshell:keybindHelp" "Show keybind help")
      (binding "bind" "Quickshell" "${mod}, SEMICOLON" "global, quickshell:powerMenu" "Open power menu")
      (binding "bind" "Quickshell" "${mod}, B" "global, quickshell:toggleBar" "Toggle desktop bar")
      (binding "bind" "Quickshell" "${mod}, N" "global, quickshell:notifications" "Toggle notification history")
      (binding "bind" "Quickshell" "${modshift}, N" "exec, ${ipc} notifications clear" "Clear notification history")
      (binding "bind" "Quickshell" "${mod}, P" "global, quickshell:clipboardHistory" "Toggle clipboard history")
      (binding "bind" "Quickshell" "${modshift}, P" "exec, ${ipc} clipboard clear" "Clear clipboard history")
      (binding "bind" "Quickshell" ", PRINT" "exec, ${ipc} tools screenshotEdit" "Select screenshot area and edit")
      (binding "bind" "Quickshell" ", PAUSE" "exec, ${ipc} tools voiceStart" "Start voice dictation")
      (binding "bindr" "Quickshell" ", PAUSE" "exec, ${ipc} tools voiceStop" "Stop voice dictation")

      (binding "bind" "T3 Code" "Control_L SHIFT, 2" "global, com.t3tools.T3Code:capture-window" "Capture window into T3 Code")

      (binding "bind" "Hardware" ", XF86Bluetooth" "exec, bcn" "Toggle Bluetooth")
      (binding "binde" "Hardware" ", XF86AudioRaiseVolume" "exec, pamixer -i 5 && ${ipc} osd volume" "Raise volume")
      (binding "binde" "Hardware" ", XF86AudioLowerVolume" "exec, pamixer -d 5 && ${ipc} osd volume" "Lower volume")
      (binding "binde" "Hardware" ", XF86AudioMute" "exec, pamixer -t && ${ipc} osd volume" "Mute speakers")
      (binding "binde" "Hardware" ", XF86AudioMicMute" "exec, micmute" "Mute microphone")
      (binding "binde" "Hardware" ", XF86MonBrightnessUp" "exec, brightnessctl set 10%+ && ${ipc} osd brightness" "Raise brightness")
      (binding "binde" "Hardware" ", XF86MonBrightnessDown" "exec, brightnessctl set 10%- && ${ipc} osd brightness" "Lower brightness")
      (binding "bindl" "Media" ", XF86AudioPlay" "exec, playerctl play-pause" "Play or pause media")
      (binding "bindl" "Media" ", XF86AudioPause" "exec, playerctl play-pause" "Play or pause media")
      (binding "bindl" "Media" ", XF86AudioStop" "exec, playerctl stop" "Stop media")
      (binding "bindl" "Media" ", XF86AudioPrev" "exec, playerctl previous" "Previous track")
      (binding "bindl" "Media" ", XF86AudioNext" "exec, playerctl next" "Next track")

      (binding "bind" "Zoom" "${modshift}, mouse_down" "zoom-in" "Zoom in")
      (binding "bind" "Zoom" "${modshift}, mouse_up" "zoom-out" "Zoom out")
    ]
    ++ lib.optional (!lean)
    (binding "bind" "Quickshell" "${mod}, Q" "exec, katana-switch" "Toggle Kanata layout")
    ++ workspaces;

  luaCombo = combo: let
    parts = lib.splitString ", " combo;
    key = lib.last parts;
    modList = lib.filter (m: m != "") (
      lib.splitString " " (lib.concatStringsSep " " (lib.init parts))
    );
    luaMods =
      map (m:
        if m == "Control_L"
        then "CTRL"
        else m)
      modList;
    prefix = lib.concatStringsSep " + " luaMods;
  in
    if prefix == ""
    then key
    else "${prefix} + ${key}";
  luaEscape = lib.replaceStrings ["\\" "\""] ["\\\\" "\\\""];
  toLuaDispatcher = dispatcher: let
    parts = lib.splitString ", " dispatcher;
    name = lib.head parts;
    arg = lib.concatStringsSep ", " (lib.tail parts);
    dirMap = {
      l = "left";
      d = "down";
      u = "up";
      r = "right";
    };
  in
    if name == "exec"
    then ''hl.dsp.exec_cmd("${luaEscape arg}")''
    else if name == "global"
    then ''hl.dsp.global("${arg}")''
    else if name == "killactive"
    then "hl.dsp.window.close()"
    else if name == "togglefloating"
    then ''hl.dsp.window.float({ action = "toggle" })''
    else if name == "fullscreen"
    then ''hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" })''
    else if name == "movewindow"
    then
      if arg == ""
      then "hl.dsp.window.drag()"
      else ''hl.dsp.window.move({ direction = "${arg}" })''
    else if name == "resizewindow"
    then "hl.dsp.window.resize()"
    else if name == "movetoworkspace"
    then ''hl.dsp.window.move({ workspace = ${
        if lib.hasPrefix "+" arg
        then ''"${arg}"''
        else arg
      } })''
    else if name == "movefocus"
    then ''hl.dsp.focus({ direction = "${dirMap.${arg}}" })''
    else if name == "resizeactive"
    then let
      xy = lib.splitString " " arg;
    in ''hl.dsp.window.resize({ x = ${lib.head xy}, y = ${lib.elemAt xy 1}, relative = true })''
    else if name == "workspace"
    then ''hl.dsp.focus({ workspace = ${arg} })''
    else if name == "zoom-in"
    then ''function() local f = tonumber(hl.get_config("cursor.zoom_factor")) or 1 if f < 1 then f = 1 end hl.config({ cursor = { zoom_factor = f * 1.5 } }) end''
    else if name == "zoom-out"
    then ''function() local f = tonumber(hl.get_config("cursor.zoom_factor")) or 1 f = f / 1.5 if f < 1 then f = 1 end hl.config({ cursor = { zoom_factor = f } }) end''
    else throw "keybinds.nix: unknown Hyprland dispatcher '${name}'";
  toLuaBind = entry: let
    opts =
      if entry.mode == "bindm"
      then {mouse = true;}
      else if entry.mode == "bindr"
      then {release = true;}
      else if entry.mode == "binde"
      then {repeating = true;}
      else if entry.mode == "bindl"
      then {locked = true;}
      else if entry.mode == "bind"
      then {}
      else throw "keybinds.nix: unknown bind mode '${entry.mode}'";
  in {
    _args =
      [
        (luaCombo entry.combo)
        (lib.generators.mkLuaInline (toLuaDispatcher entry.dispatcher))
      ]
      ++ lib.optional (opts != {}) opts;
  };
  helpEntry = entry: {
    inherit (entry) category description;
    combo =
      lib.replaceStrings
      ["SUPER" "ALT" "SHIFT" "Control_L" "RETURN" "SPACE" "TAB" "PERIOD" "SEMICOLON" "SLASH" "PRINT" "PAUSE" "mouse:272" "mouse:273" "mouse_down" "mouse_up"]
      ["Super" "Mod" "Shift" "Ctrl" "Enter" "Space" "Tab" "." ";" "/" "Print" "Pause" "Mouse Left" "Mouse Right" "Wheel Down" "Wheel Up"]
      entry.combo;
  };
in {
  inherit entries;
  # Lua binds for wayland.windowManager.hyprland.settings (configType = "lua").
  # Every mode lands in `bind`; the mode is encoded in bind opts.
  bind = map toLuaBind entries;
  help = map helpEntry entries;
}
