{
  lib,
  inputs,
  pkgs,
  ...
}: let
  agents = import ./skills.nix {inherit lib inputs;};
  claudeDefaults = import ./claude-defaults.nix {inherit pkgs;};
in {
  home.activation.claudeDefaults = lib.hm.dag.entryAfter ["writeBoundary"] ''
    run ${lib.getExe claudeDefaults} "$HOME"
  '';

  home.file = lib.listToAttrs (
    lib.concatMap (dir:
      lib.mapAttrsToList (name: source: {
        name = "${dir}/${name}";
        value = {
          inherit source;
          recursive = true;
        };
      })
      agents.skills)
    agents.skillDirs
    ++ map (target: {
      name = target;
      value.source = agents.instructions;
    })
    agents.instructionTargets
  );
}
