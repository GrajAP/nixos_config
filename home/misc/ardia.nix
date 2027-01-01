{
  config,
  look,
  ...
}: let
  colors = config.lib.stylix.colors.withHashtag;

  roles = with colors; {
    accent = base0D;
    formAccent = base0D;
    formAccentPressed = base07;
    onPrimary = base01;
    destructive = base08;
    warning = base0A;
    success = base0B;

    textPrimary = base05;
    textTab = base05;
    textSecondary = "${base05}cc";
    textTertiary = "${base05}99";
    placeholder = "${base05}99";
    iconDisabled = base04;

    tabPressed = base03;
    tabSelected = base02;
    tabSelectedText = base05;
    tabSelectedBorder = [base03 base03];
    pinnedResting = base02;
    pinnedRestingStroke = base03;
    pinnedSelectedFill = base03;
    pinnedSelectedRim = base0D;
    pinnedSelectedOutline = base04;
    groupFill = base01;
    groupBorder = base02;
    faviconTile = base02;
    dropZoneFill = "${base0D}33";

    toolbarHover = base02;
    toolbarPressed = base03;
    urlPill = base02;
    rowSelected = base02;
    commandBarSelected = base03;
    commandBarHover = base02;
    chipBorder = base03;
    goButtonIdle = base03;
    goButtonHover = base07;
    goButtonPressed = base0D;
    ntpBarSolid = base02;
    ntpBarBorder = base03;

    # Framed: the browser chrome continues the bar.
    panel = look.shell or base00;
    panelBorder = base03;
    divider = base02;
    grain = 0;
    scrim = "${base01}99";
    popoverFill = base00;
    popoverTint = base00;
    popoverBorder = base03;
    popoverRowPressed = base03;
    promptFill = base02;
    promptFillHover = base03;
    promptFillPressed = base04;
    toastFill = base00;
    tooltipFill = base01;
    tooltipRing = base03;
    tooltipText = base05;
    hudCloseFill = base02;
    hudCloseHover = base03;
    hudCloseBorder = base04;
    hudCloseGlyph = base05;

    control = base02;
    controlHover = base03;
    controlPressed = base04;
    controlBorder = base03;
    field = base01;
    fieldBorder = base03;
    toggleOff = base03;
    switchOff = base03;
    knobBorder = base04;
    ringRadioFill = base02;
    ringRadioBorder = base04;
    ringRadioOn = base0D;
    selection = "${base0D}4d";
    searchFlash = "${base0A}66";
    badgeFill = base03;
    progressTrack = base02;
  };
in {
  xdg.configFile = {
    "ardia/config/config.json".text = builtins.toJSON {theme = "catppuccin-mocha";};
    "ardia/config/themes/catppuccin-mocha.json".text = builtins.toJSON {
      dark = roles;
      light = roles;
    };
  };
}
