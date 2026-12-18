# Feedback about the plugin: GitHub issue drafts

Read this when the session hit friction with epic-helper itself and you are about to offer, or the user asked, to report it. Issues go to the plugin's repository (`epic-run help` names it). Filing one publishes text, so nothing is sent without the user's approval of the exact draft.

## When to offer (at most once per session)

Offer only on friction with the plugin, not with physics or the ePIC software:
- an `epic-run` stage or command failed, or refused something the user needed;
- you worked around the plugin (ran a command by hand that `epic-run` should do, edited a file it should own);
- a reference digest or the skill was wrong or missing what you needed;
- the user said it was slow, confusing or should be easier.

Offer it as one line at the end of the Step 4 report (or after reporting a failure), not mid-task: `Plugin feedback: <one line>. Want me to draft an issue for the epic-helper maintainers?` If the user says no, don't ask again this session.

## Steps

1. `"$EPIC_RUN" feedback [<run dir>] --title "<short title>"` writes `feedback/<time>-<slug>.md`: versions, tag, runtime, and for a run its stage table, the command and error lines of the stage that failed (or had the most errors). Paths, the host name, the user name and emails are already replaced.
2. Fill in the three sections in that file, one or two sentences each: what the user asked (the kind of task, not their unpublished physics), what happened, what would have helped. Delete the HTML comments.
3. Show the whole draft to the user and ask, with these options (numbered on Codex; plain labels in `AskUserQuestion`):
   1. **Send it** to the epic-helper issues.
   2. **Edit it** first (say what to change).
   3. **Don't send** (the draft stays in `feedback/`; delete it if they want).
4. Only after option 1, check for duplicates if `gh` is logged in: `gh issue list --repo <repo> --state all --search "<two or three key words>" --limit 5`. If one matches, show it and ask whether to add a comment there instead (`gh issue comment <n> --repo <repo> --body-file <draft>`, again after approval) or file anyway.
5. `"$EPIC_RUN" feedback --send <draft>`. It refuses a draft that still has unfilled sections or private details. With `gh` logged in it files the issue and prints its URL; otherwise it prints a link that opens the filled-in issue on GitHub for the user to submit. Give the user the URL or the link.

## Rules

- Never run `--send` or `gh issue ...` without the user's explicit pick of **Send it** for this draft. A general "go ahead" earlier in the session does not count.
- Don't paste data, plots, file contents beyond what `feedback` collected, or text the user marked private.
- One issue per problem. Don't file the expected noise that the skill already explains (for example the far-forward `No matrix found` errors).
- On Codex, `feedback --send` and `gh` need network access: request escalation.
