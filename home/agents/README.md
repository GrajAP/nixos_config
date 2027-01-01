# My agent setup

Rules and skills for the AI agents I use: Claude Code, Codex, OpenCode and Gemini. NixOS links them on all my machines, so I change something once and every agent gets it.

- `AGENTS.md`: how agents should work with me
- `skills/`: one folder per skill
- `prompts/`: Theo's standalone prompts from recent videos (`t3dotgg/tstack` PR #51 and video patterns)
- `skills.nix`: list of skills and where they go
- `claude-defaults.nix`: default model for Claude Code
- `default.nix`: home-manager module that links everything

## Skills

| Skill | What it does |
| --- | --- |
| `audit` | reads my old chats, finds mistakes agents keep making and proposes rules |
| `fleet` | knows my machines and how to rebuild them |
| `grill-me` | asks me hard questions about a plan, one at a time |
| `html-upload` | puts an HTML page on my server and gives me a link |
| `media-creation` | makes and posts reels for Bespotted using a phone plugged into the server |
| `model-pick` | which model for which job |
| `show-your-work` | agent has to prove that it works |
| `sol-loop` | a different model reviews the change until it's ok |
| `unslop` | cleans up AI-looking code and text |

Everything in Theo's `tstack` is linked too, from the `tstack` flake input: `full-send`, `full-stop`, `file-pr`, `babysit-pr`, `catch-up`, `council`, `modernize`, `takeover`, `leaving-pr-comments` and whatever he adds next. lenovo updates that input every night. `sol-loop` is also his idea, but I don't have GPT Sol so I rewrote it and mine wins.

Default model on every host: Claude Opus 5.6, effort high (`claude-defaults.nix`). Rebuild sets it again, so change it there.

## Where it goes

| From | To |
| --- | --- |
| `skills/<name>/` | `~/.config/opencode/skills`, `~/.claude/skills`, `~/.agents/skills`, `~/.codex/skills` |
| `AGENTS.md` | `~/.config/opencode/AGENTS.md`, `~/.claude/CLAUDE.md`, `~/.agents/AGENTS.md`, `~/.gemini/GEMINI.md` |

Opus 5.6 is the exception: the `claude` wrapper in `apps/t3code/package.nix` hides `~/.claude/CLAUDE.md` from it. Project files still load.

lenovo also has `hosts/lenovo/claude-guide.md`, linked to `/etc/claude-code/CLAUDE.md`: facts about that machine. Claude Code loads it for every model, Opus 5.6 too.

`~/.codex/AGENTS.md` isn't linked because it has its own local content. lenovo has no home-manager, so `system/agents/default.nix` does the same there with a oneshot service.

## New skill

Make `skills/<name>/SKILL.md` and run `./rebuild.sh`. It needs `name` and `description` at the top. Agents see only the description until they load the skill, so write there when to use it.
