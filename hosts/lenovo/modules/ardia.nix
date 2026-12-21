{
  lib,
  unstablePkgs,
  ...
}: let
  ardia = unstablePkgs.callPackage ../../../apps/ardia/package.nix {
    extraFlags = ["--password-store=basic"];
  };
in {
  users.users.grajpap.packages = [ardia];

  # Headless Ardia for agents: `systemctl --user start ardia`, then `ardia browse`.
  # Not started at boot, it takes about 700 MB next to production.
  systemd.user.services.ardia = {
    description = "Ardia browser on a virtual screen";
    unitConfig.ConditionUser = "grajpap";
    environment = {
      WLR_BACKENDS = "headless";
      WLR_LIBINPUT_NO_DEVICES = "1";
      XDG_SESSION_TYPE = "wayland";
      RUST_LOG = "warn";
    };
    serviceConfig = {
      ExecStart = "${lib.getExe unstablePkgs.cage} -- ${lib.getExe ardia}";
      Restart = "on-failure";
      MemoryMax = "2500M";
    };
  };
}
