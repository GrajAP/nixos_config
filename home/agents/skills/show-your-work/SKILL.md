---
name: show-your-work
description: Prove that work actually works with evidence. Use when I ask to show your work, prove it works, prove it live, demonstrate the change, or when I say I doubt the claim.
---

# Show your work

Don't tell me it works, show me.

1. Code: run the real test or check and paste the part of the output that proves it. If it's a terminal screenshot, say which command it was.
2. UI: take a screenshot with the T3 preview tools and say what I'm looking at. A recording is even better.
3. Infra: `systemctl status`, a log line or a probe, something that shows the machine is really in that state.
4. PR: link it, or give the commit hash, so I can find it later.

## Answer like this

- What changed: one line.
- Proof: one bullet per claim, with the command, link or screenshot.
- Not checked: what you didn't test, especially if I can't see it from here.

If a test fails, show it and say what's next. That's still better than telling me it's fine.
