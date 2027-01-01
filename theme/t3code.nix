# T3 Code theme JSON built from the Stylix palette.
{
  lib,
  stylixColors,
  # Near-black of the bar and frame, reused for the sidebar and title bar.
  shell,
}: let
  c = stylixColors.withHashtag;

  channels = color: map (at: lib.fromHexString (builtins.substring at 2 color)) [1 3 5];
  hex = value: lib.fixedWidthString 2 "0" (lib.toLower (lib.toHexString value));
  # `amount` percent of `color` over `base`, for tinted surfaces.
  over = base: color: amount:
    "#"
    + lib.concatStrings (lib.zipListsWith
      (back: front: hex ((back * (100 - amount) + front * amount) / 100))
      (channels base)
      (channels color));
  tint = over c.base00;
  accentSurface = tint c.base0D 20;
in
  builtins.toJSON {
    version = 1;
    name = stylixColors.scheme;
    appearance = "dark";
    canvas = c.base00;
    accent = c.base0D;
    colors = {
      canvas = c.base00;
      chrome = shell;
      toolbar = shell;
      toolbarForeground = c.base05;
      toolbarBorder = c.base01;
      toolbarControl = c.base01;
      toolbarControlForeground = c.base05;
      toolbarControlHover = c.base02;
      surface = c.base00;
      surfaceRaised = c.base01;
      surfaceOverlay = tint c.base01 70;
      text = c.base05;
      textMuted = c.base04;
      border = tint c.base02 80;
      input = over c.base02 c.base03 30;
      focus = c.base0D;
      accent = c.base0D;
      accentForeground = shell;
      secondary = c.base01;
      secondaryForeground = c.base05;
      muted = c.base01;
      mutedForeground = c.base04;
      placeholder = over c.base03 c.base04 30;
      secondaryLabel = c.base04;
      iconMuted = over c.base03 c.base04 30;
      error = c.base08;
      errorForeground = c.base08;
      errorSurface = tint c.base08 16;
      warning = c.base0A;
      warningForeground = c.base0A;
      warningSurface = tint c.base0A 14;
      update = c.base0B;
      updateForeground = c.base0B;
      updateSurface = tint c.base0B 16;
      inherit accentSurface;
      accentSurfaceForeground = c.base06;
      messageSurface = c.base01;
      messageForeground = c.base05;
      messageAction = c.base02;
      messageActionForeground = c.base05;
      messageActionHover = over c.base02 c.base03 30;
      codeBackground = shell;
      codeForeground = c.base05;
      searchMatchBackground = tint c.base0A 26;
      searchMatchForeground = c.base06;
      searchMatchActiveBackground = c.base0D;
      searchMatchActiveForeground = shell;
      sidebar = shell;
      sidebarForeground = c.base05;
      sidebarMutedForeground = c.base04;
      sidebarControlSurface = c.base01;
      sidebarRowHover = c.base00;
      sidebarRowActive = c.base01;
      sidebarRowSelected = c.base01;
      sidebarBorder = c.base01;
      terminalBackground = c.base00;
      terminalForeground = c.base05;
      terminalCursor = c.base0D;
      terminalSelection = c.base02;
      terminalScrollbar = c.base02;
      terminalScrollbarHover = c.base03;
    };
    css = ''
      .dark .chat-markdown-codeblock { border: 1px solid ${c.base01}; }
      .dark .chat-markdown a { color: ${c.base0D}; }
      .dark ::selection { background: ${c.base0D}47; }
      .dark ::-webkit-scrollbar-thumb { background: ${c.base02}; border-radius: 8px; }
      .dark ::-webkit-scrollbar-thumb:hover { background: ${c.base03}; }
    '';
  }
