# One list of skills and harness paths, used by home/agents/default.nix
# (desktops) and system/agents/default.nix (hosts without home-manager).
{
  lib,
  inputs,
}: let
  local = ./skills;
  localNames =
    lib.filter (name: builtins.pathExists (local + "/${name}/SKILL.md"))
    (builtins.attrNames (builtins.readDir local));
  # Every tstack skill, so new upstream ones arrive with the flake input. A local
  # skill of the same name wins: sol-loop is local, there is no GPT Sol access.
  tstack = "${inputs.tstack}/skills";
  tstackNames =
    lib.filter (name: builtins.pathExists "${tstack}/${name}/SKILL.md")
    (builtins.attrNames (builtins.readDir tstack));
in {
  instructions = ./AGENTS.md;

  skills =
    lib.genAttrs tstackNames (name: "${tstack}/${name}")
    // lib.genAttrs localNames (name: local + "/${name}");

  skillDirs = [
    ".config/opencode/skills"
    ".claude/skills"
    ".agents/skills"
    ".codex/skills"
  ];

  instructionTargets = [
    ".config/opencode/AGENTS.md"
    ".claude/CLAUDE.md"
    ".agents/AGENTS.md"
    ".gemini/GEMINI.md"
  ];
}
