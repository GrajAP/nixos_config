{
  lib,
  heavy,
  lean,
  ...
}: {
  imports =
    [
      # Communication and development tools
      ./communication.nix
      ./development.nix

      # Screen time tracking
      ./activitywatch.nix
    ]
    ++ lib.optionals (!lean) [
      # Guitar amp and audio plugins
      ./bass.nix
    ]
    ++ lib.optionals heavy [
      # Gaming workflows: fleet.heavy.enable, set per host
      ./gaming.nix

      # Voice workflows: resident Whisper large-v3-turbo, too heavy for the laptop CPU
      ./voice.nix
    ];
}
