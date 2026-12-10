---
name: unslop
description: Remove AI slop from code and copy. Use when the user asks to clean up, unslop, de-slop, remove unnecessary comments or filler, trim unused code or imports, tighten prose or docs, delete em dashes, or shorten anything written.
---

# Unslop

Remove the AI junk from code and text without changing what it does or means. Follow the repo's style. For text, write in first person.

1. Comments: delete the ones that repeat the code. Keep constraints, workarounds and ticket links.
2. Dead code: unused imports, variables, props, helpers, commented-out blocks, placeholder branches.
3. Text, docs, UI: cut filler ("certainly", "in summary", "it's worth noting"), hedging and intros. Short sentences, conclusion first. Over 20 words: split it or cut it.
4. Dashes: no em or en dashes anywhere. Use a comma, colon or hyphen.
5. Run the repo's format, lint and typecheck. Nothing should work differently.

## Careful

- If removing something changes behavior or tests, stop and check again.
- Only clean what I asked for, no refactors on the side.
- Keep workarounds I told you to keep.
- If the repo has a style guide, it beats this file.
