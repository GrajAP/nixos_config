{
  config,
  lib,
  pkgs,
  ...
}: let
  # tuigreet only knows ANSI names. Stylix sets the console palette, where blue
  # is the accent of the theme.
  greeterTheme =
    lib.optionalString (config.fleet.theme != "catppuccin-mocha")
    " --theme 'container=black;border=darkgray;title=blue;text=white;greet=white;prompt=gray;input=white;time=blue;action=darkgray;button=blue'";
in {
  security.pam.services.greetd = {
    enableGnomeKeyring = true;
    # Fingerprint and automatic login do not provide the password that
    # pam_gnome_keyring needs to unlock login.keyring.
    fprintAuth = false;
  };

  services = {
    pulseaudio.enable = false;
    openssh = {
      enable = true;
      openFirewall = false;
      settings = {
        AllowUsers = ["grajpap"];
        KbdInteractiveAuthentication = false;
        PasswordAuthentication = false;
        PermitRootLogin = "no";
      };
    };
    greetd = {
      enable = true;
      useTextGreeter = true;
      settings = {
        default_session = {
          command = "${pkgs.tuigreet}/bin/tuigreet --time --remember --asterisks${greeterTheme} --cmd '${pkgs.uwsm}/bin/uwsm start -e -D Hyprland hyprland.desktop'";
          user = "greeter";
        };
      };
    };

    gnome.glib-networking.enable = true;
    # Nextcloud uses Secret Service to persist its app password between logins.
    gnome.gnome-keyring.enable = true;
    logind.settings.Login = {
      HandleLidSwitch = "suspend";
      HandleLidSwitchExternalPower = "lock";
    };

    udisks2.enable = true;
    gvfs.enable = true;
    printing.enable = true;
    fstrim.enable = true;
  };

  # Persistent catch-up runs fstrim right at boot; on the Samsung 950 PRO root
  # the trim saturates the disk for many minutes unless it yields to other IO.
  systemd.services.fstrim.serviceConfig = {
    IOSchedulingClass = "idle";
    CPUSchedulingPolicy = "idle";
    Nice = 19;
  };

  hardware.logitech.wireless.enable = true;
}
