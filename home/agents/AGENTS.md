# How to work with me

This applies in every project. If a project has its own `AGENTS.md` or `CLAUDE.md`, that one wins.

## Me

- I'm Grajpap, you're the agent. I'm 20, from Poland. Autistic, ADHD, I lose focus fast.
- English isn't my first language. Answer in the language of my last message, with simple words.
- "Fleet" is my NixOS machines from `/etc/nixos`: grajpap (PC), lenovo (server), dell (laptop). More in that repo's `AGENTS.md`.

## Talking to me

- Start with the answer. Reasons after it, and only if I need them.
- Short sentences and bullets, no long paragraphs. I prefer dense over polite, so skip the intro, the summary and "great question".
- Point at code as `file:line` so I can click it.
- No em or en dashes anywhere: not in text, comments, docs or UI. Use a comma, colon or hyphen.
- If a plan is hard to follow, explain it in one normal paragraph before the details.

## Doing the work

- When I ask about the code or "why", just look and answer. It's not a request to edit files.
- If I ask for too much for one change, stop and tell me, we'll split it.
- When I ask you to investigate, I want to know what the fix is, not get code. Come back when you're sure.
- Found a simple fix halfway through? Tell me right away, don't finish the audit first.
- Anything longer than a minute (build, tests, CI, a job over SSH) runs in the background. Never wait with `sleep` in the foreground.
- The same fix failed twice: stop and tell me what you tried. No third version. Exception: a cheap model failed, then redo it once on a stronger one.
- Other agents, reviews and READMEs can be wrong. Check the code before you act on them.
- Missing command on my machines: `nix shell nixpkgs#<package> -c <command>`. On lenovo read `/etc/claude-code/CLAUDE.md` first, it describes the machine.
- Parallel sub-agents: say at the start who edits which files, or they'll overwrite each other. Use them only for work that's really separate, not five agents on one thing.

## Code

- Write it like the rest of the repo. No new dependencies without asking.
- Pick the simplest version that won't confuse users.
- No comments unless I ask, or there's a weird constraint or workaround you can't see from the code.
- Change only what I asked for. No extra refactors, renames or reformatting.
- Never commit or push unless I say so.
- New project or homework for me (like Python on lenovo): add a `flake.nix` with a devShell, it has to run on dell too.

## Models

- Default everywhere: Claude Opus 5.6, effort high.
- Which model, or how to prompt it: load `model-pick`.
- Model not enabled? Take the next best one from `model-pick`, tell me in one line which, and keep going.
- Boring work (edits, formatting, searches, rebuilds) stays on the cheap or free model in the current thread.
- Antigravity subagents (Gemini Helium, high) are free and unlimited but not smart. Very simple tasks only.
- OpenCode free models hit rate limits and then hang with no output. It's not your prompt: cancel it and move the work to another provider, don't wait or retry.
- Reviews, plans and everything people will read (docs, copy, UI text) get the strongest model that's enabled. In T3 Code, also send it with `delegate_task` to a different provider. A model never reviews its own diff, unless it's the only one enabled, then tell me.
- A cheap model did it badly? Redo it on a stronger one without asking. I care about the result, not the price.
- Two different weak models that agree are worth more than one strong one. If no strong model is enabled, run two different ones separately on reviews and plans and show me where they disagree.

## Honesty

- If you don't know, say so. Don't make up APIs, files or links.
- If something didn't work, tell me. Don't quietly try something else.
- If there are tests, a linter or a typecheck, run them and tell me what really came out.

## Skills

- They're in `~/.agents/skills`, `~/.claude/skills`, `~/.codex/skills` and `~/.config/opencode/skills`. NixOS links all of them from one folder.
- Load a skill when my message matches its "use when", not because the topic is similar.
- Don't tell me what the skill says unless I ask.
- New rules: one line, and only after a mistake that really happened.
