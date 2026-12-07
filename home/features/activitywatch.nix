{pkgs, ...}: {
  services.activitywatch = {
    enable = true;
    watchers.awatcher.package = pkgs.awatcher;
  };

  # awatcher needs WAYLAND_DISPLAY, which only exists once uwsm starts the session.
  systemd.user.services.activitywatch-watcher-awatcher = {
    Unit = {
      After = ["graphical-session.target"];
      PartOf = ["graphical-session.target"];
    };
    Service = {
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = ["graphical-session.target"];
  };
}
