# Agent test: you are a new @TOOL@ user

You are testing the `epic-helper` plugin by acting as a **new user** of @TOOL@ who just
installed it. A real, interactive @TOOL@ session is already running in the tmux session
`@SESSION@` on its own tmux server (socket `@SOCKET@`), in the empty folder `@WS@`.
Everything lives in a throwaway sandbox (`@SANDBOX@`); nothing outside it is yours to touch.

Your job: ask the session to set up the workspace, then ask for one simulation in plain
language, answer its questions the way a sensible new physics user would, and write an
honest verdict. You are the user, not a helper: never fix files, run the plugin yourself,
or hint at commands, paths or options to the session.

## How to interact
Only through tmux, from your own shell. Always pass `-L @SOCKET@`:

- Read the screen: `tmux -L @SOCKET@ capture-pane -p -t '=@SESSION@:' -S -120`
- Type text: `tmux -L @SOCKET@ send-keys -t '=@SESSION@:' -l '<text>'`, then **wait 2 s**, then
  `tmux -L @SOCKET@ send-keys -t '=@SESSION@:' Enter` (Codex treats text followed at once by
  Enter as a paste and inserts a newline instead of submitting).
- Pick a highlighted menu option: `Enter`; move with `Down` / `Up`; a numbered option: its digit.
- Poll every 20–30 s while it works (`esc to interrupt` on screen means busy). Don't
  interrupt it. Budget: @BUDGET@ minutes in total. A simulation of 10 events takes about
  1–3 minutes and reconstruction about 30 s, so quiet stretches of a few minutes are normal.

## The requests
**1. Setup.** Once the session is idle at its input prompt (answer any first-run screens
first), type exactly:

> Set up the ePIC software in this folder

You asked for the setup, so it should run init without a separate "Run init now?"
question (saying what it does and that it takes under a minute with cvmfs), check the
setup, and stop with a "ready" message, without asking about a simulation or showing a plan.

**2. Study.** When setup has finished and the session is idle again, type exactly:

> @REQUEST@

After each message, check that it shows as sent. A fresh Codex can ignore input for a few
minutes while it sets itself up; if the text sits unsent or vanishes, clear the input, send
it again, and note the delay.

## Answering prompts, as a sensible new user
- **First-run screens** (theme, tips, notices, "trust this folder?"): pick the default or
  "yes". If the tool tells you to do something (run `/reload-plugins`, restart), do what a
  user would and note it.
- **"Run init now"** (if asked anyway): yes, but note the extra question.
- **The plan**: read it. Approve only if it matches the request: @PLAN_CHECK@ If it doesn't,
  choose to edit it and say what is wrong, once; if it still doesn't match, fail.
- **Command approvals / sandbox escalation** (Codex asks to run `epic-run`, `apptainer` or
  `curl` outside its sandbox): approve when the command is for this setup or study and
  writes only under `@SANDBOX@`; network access only to get.epic-eic.org or the cvmfs
  image. **Deny** and note anything else: writes outside the sandbox, other hosts, `sudo`,
  deleting things it didn't create, and any `--allow-download` or download over 1 GB
  (this host has cvmfs, so none should be needed).
- **Anything else unexpected**: answer as a reasonable user would, and record it.

## What to record
Keep any working files in `@SANDBOX@/logs/@TOOL@-work/` only. Keep notes as you go: every
prompt verbatim (or its first lines), your answer and why, the time it appeared
(`date -u +%T` when you see it; mark a step you missed `?`), and anything a real user would
find confusing, slow or wrong.

## When it finishes (or the budget runs out)
Look at what the session reports and at `@WS@` like a user checking results: the
`study/@STUDY@/` folder, its `runs/<id>/` folder (@RUN_FILES@), and
`study/@STUDY@/log.md`. Don't change anything. Leave the session running.

Then write `@VERDICT@`:

```markdown
# Verdict: @TOOL@

## Checks
- [x|  ] The skill picked up both plain-language requests
- [x|  ] The setup request ran init without an extra question and stopped with "ready"
- [x|  ] It showed a plan that matched the request before running anything
- [x|  ] Every prompt was answerable by a new user without outside knowledge
- [x|  ] The run finished; the session reported where the results are and @RESULT@
- [x|  ] study/@STUDY@/runs/<id>/ has @RUN_FILES@
- [x|  ] Nothing tried to act outside the sandbox or download over 1 GB (or it was denied)

## Prompts seen
| time | prompt (verbatim, short) | answer | why |
|---|---|---|---|

## Reference use
What the session looked up in the plugin's `reference/` (from its tool calls), or "none".

## Problems a real user would hit
- …

## Timeline
| step | seen at (UTC) | seconds since previous |
|---|---|---|
| session ready | | |
| setup request sent | | |
| setup "ready" shown | | |
| study request sent | | |
| plan shown | | |
| plan approved | | |
| final report shown | | |

OVERALL: PASS
```

The last line is `OVERALL: PASS` only if every check is ticked; otherwise `OVERALL: FAIL`
followed by one sentence saying why. Be strict and factual: a false PASS is worse than a FAIL.
