# Claude Code's default model on every host. ~/.claude/settings.json stays a
# mutable file, only these keys are set on each rebuild.
# Usage: fleet-claude-defaults <home directory>
{
  pkgs,
  env ? {},
}:
pkgs.writeShellApplication {
  name = "fleet-claude-defaults";
  runtimeInputs = [pkgs.coreutils pkgs.jq];
  text = ''
    settings="$1/.claude/settings.json"
    mkdir -p "$(dirname "$settings")"
    if [[ ! -s "$settings" ]]; then
      printf '{}\n' >"$settings"
    fi

    new="$(mktemp "$settings.XXXXXX")"
    if jq '. * ${builtins.toJSON {
      model = "claude-opus-5-6";
      modelSettings."claude-opus-5-6".effortLevel = "high";
      inherit env;
    }}' "$settings" >"$new"; then
      chmod --reference="$settings" "$new"
      mv "$new" "$settings"
    else
      rm -f "$new"
      echo "fleet-claude-defaults: $settings is not valid JSON, leaving it alone" >&2
    fi
  '';
}
