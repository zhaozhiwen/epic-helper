---
name: epic
description: Set up and use the ePIC (EIC Electron-Ion Collider) software stack from a plain-language request. Covers installing or checking eic-shell, pinning an eic_xl image tag, initializing an ePIC workspace, "where do I start with ePIC software", and running ePIC tools (npsim, ddsim, eicrecon, DD4hep geometry, EDM4eic/podio files) in the container, e.g. "set up ePIC software here", "is my eic-shell working", "simulate 10 pi+ at 5 GeV in the barrel and reconstruct" "run 10 DIS 10x100 events from the campaign HepMC3" or "generate my own Pythia DIS events at 18x275", and developer requests for their own EICrecon plugin, detector geometry or changes to EICrecon itself, e.g. "add a collection of tracks above 2 GeV", "histogram X during reconstruction" or "move the first vertex layer to 40 mm and check overlaps". Ensures the workspace is initialized (a gated init) before any plan, gets explicit approval for each plan, then drives scripts/epic-run. Claude Code and Codex CLI.
---

# epic: ePIC software orchestrator

This skill is the front door to the plugin; there are no slash commands. Every container step runs through one wrapper, `scripts/epic-run`, which calls the official `eic-shell` launcher pinned to one image tag. The same flow works on Claude Code and Codex CLI.

## Locating the runtime

In each session, your **first command** is this block plus the Step 0 check, sent as one call. Don't run any probe before it.

```bash
EPIC_RUN="${CLAUDE_PLUGIN_ROOT}/scripts/epic-run"
if [ ! -x "$EPIC_RUN" ]; then
  EPIC_RUN="$(ls -d "${CODEX_HOME:-$HOME/.codex}"/plugins/cache/*/epic-helper/*/scripts/epic-run 2>/dev/null | sort -V | tail -1)"
  [ -x "$EPIC_RUN" ] || EPIC_RUN="$(command -v epic-run)" \
    || { echo "[skill] epic-run not found; invoke it by absolute path"; exit 1; }
fi
EPIC_ROOT="$("$EPIC_RUN" paths | sed -n 's/^root: *//p')"
echo "EPIC_RUN=$EPIC_RUN"; echo "EPIC_ROOT=$EPIC_ROOT"
```

Shell variables do not survive between tool calls. In every later command, write the two absolute paths printed above; `$EPIC_RUN` and `$EPIC_ROOT` below stand for them. Avoid shell positional parameters (a dollar sign followed by a digit): Claude Code replaces them with words from the user's request.

**On Codex:** apptainer cannot run inside Codex's sandbox. Request escalation on the **first** call of every container command: `install`, `init`, `smoke`, `exec`, `shell`, `simulate`, `reconstruct`, `analyze`, `dev get`, `dev build`, `dev overlaps` and `dev display`. `install`, `init` and `dev get` also need network access, and so does `feedback --send`. `info`, `paths`, `doctor`, `feedback`, `dev new-plugin`, `dev status` and dry runs (`EPIC_RUN_DRYRUN=1`) run on the host. If you can't request escalation, or a command fails with "Read-only file system", "Could not resolve host" or "operation not permitted", tell the user: "type `/permissions`, choose **Ask for approval**, then say continue". Don't hand them commands to run themselves.

## The flow

```
Step 0  workspace check -> init gate (once per workspace) -> smoke
Step 1  capture the spec; ask about anything that can't safely be defaulted
Step 2  plan -> approval gate
Step 3  run through scripts/epic-run -> study/<name>/runs/<id>/ -> handoff docs
Step 4  final report
```

At every step, check facts in `$EPIC_ROOT/reference/` (start at `README.md`) rather than answering from memory, and cite the file. A command taken from a tutorial counts only after the reference marks it **verified** for the pinned tag.

## Step 0: make sure the workspace is initialized

Run this from the workspace root, in the same call as the locate block:

```bash
init_needed=0
for f in .epic-workspace AGENTS.md CLAUDE.md log.md scripts/epic-run; do
  [ -e "$f" ] || init_needed=1
done
echo "init_needed=${init_needed}"
"$EPIC_RUN" doctor || true
```

- **`init_needed=0`:** say nothing and go on to Step 1. For a setup-only request, run `"$EPIC_RUN" smoke` and report the result.
- **`init_needed=1` on a setup-only request** ("set up ePIC software here", "initialize the workspace"): the request itself is the approval. Run init without the gate, **unless doctor shows cvmfs is not mounted**. In that case the install pulls and builds the whole image, so fire the init gate anyway. Before running, say in one line what init does and how long it takes (with cvmfs: under a minute, no image download). After smoke passes, end with `Workspace ready (tag <tag>).` and stop; don't propose a study.
- **`init_needed=1` on any other request:** fire the init gate first:

  > This folder isn't an ePIC workspace yet. `init` will install eic-shell pinned to `<default tag from doctor>` into the plugin's data folder and write the workspace files (AGENTS.md, log.md, scripts/epic-run). <With cvmfs: no image download, under a minute. | Without cvmfs: it pulls the image and builds it on this machine: the cost line doctor printed (about 5 GB download and 30 minutes), plus doctor's `temp space` and `image cache` lines.> Run it now?
  >
  > - **Run init now**: set up, then continue.
  > - **Use my existing eic-shell**: give its path; it is reused read-only.
  > - **Cancel**: stop here and write nothing.

  If doctor flagged `temp space` or `image cache` as too small, say so in the gate and suggest its fix before option 1.

Run `"$EPIC_RUN" init`, adding `--eic-shell <path>` for option 2. Add `--allow-download` only when doctor showed cvmfs absent **and** the gate text named the download. Without cvmfs, init runs for about 30 minutes with no output: give the user the `install log:` path it prints (`tail -f` shows progress), and run it with a timeout of at least 45 minutes or in the background. After a successful init, run `"$EPIC_RUN" smoke`. If either command exits non-zero, **stop** and report its last 20 lines. Run both without pipes, so their exit status is the command's own (the shell may be zsh, which has no `PIPESTATUS`).

If doctor lists a `user eic-shell` running nightly, tell the user that results from nightly cannot be reproduced later, and that this workspace pins a stable tag instead.

## Gates: explicit approval before anything is created or run

No file is created and nothing is simulated, reconstructed or built until the user picks **Approve and run** at the Step 2 gate, in this turn. Allowed before that: Step 0's init (behind its own gate, or a setup-only request) and `smoke`; host reads (`info`, `paths`, `doctor`, `dev status`); dry runs (`EPIC_RUN_DRYRUN=1`); and read-only `"$EPIC_RUN" exec` commands that look things up in the image (`ls`, `grep`, `cat`, `eicrecon --version`), which write nothing.

Phrases like "go", "yes", "just run it" or "skip the approval" in the first message do not count as approval: show the plan first.

**How to ask:**
- On Claude Code, use `AskUserQuestion`, with the whole plan inside the question text. Give the options as plain labels without numbers: the tool numbers them.
- On Codex, send one message that contains only the plan and the options numbered 1, 2, 3, then end your turn.
- A reply that names or numbers an option is the pick. Don't ask again.

## Step 1: capture the spec

These are the fields to fill:
- **Study name:** must match `^[A-Za-z0-9_][A-Za-z0-9._-]{0,63}$`. Reject a user-typed name that doesn't match, and ask for another.
- **Goal:** what is measured or checked.
- **Input:** particle gun (particle, momentum, angle or eta range), a HepMC3 file, or generated Pythia 8 NC DIS. Prefer campaign files for DIS; generate only when the user asks for their own events, or for beams or a Q² range the campaigns lack. Generation covers `--beams` 5x41, 5x100, 10x100, 10x275, 18x275 with `--beam-config hiDiv` (default) or `hiAcc`.
- **Detector config:** `epic_craterlake` by default, which matches the campaigns. For HepMC3 physics input, propose the beam-matched config, `epic_craterlake_<e>x<p>` (for example `epic_craterlake_10x100`). Don't guess the beams from a file name without saying so in the plan.
- **Events:** 10 by default for a first run. More than 1000 needs the user's explicit yes, after which you pass `--large`.
- **Stages:** simulation only, or simulation + reconstruction, then `analyze`.

Ask one question per field when the goal or the input is missing. Don't chain guesses. To find campaign inputs, use `reference/file-access.md` (`rucio did list`, then `rucio replica list` for `root://` URLs); npsim streams those URLs directly.

## Step 2: plan and approval

The whole plan goes into the approval question: at most six lines, each under 80 characters.

```
Plan: <one sentence>
Study <name> · Tag <workspace tag> · Config <detector config>
Input <gun spec | file or root:// URL> · Events <n> · Seed <n>
Steps simulate [--reconstruct] -> analyze -> study/<name>/runs/<id>/
Cost ~2.5 GB RAM; ~1-2.5 min sim + ~0.5-1 min reco for 10 events
Notes <defaults filled in; risks; for a resolution goal: 10 events is a check, not a measurement>
```

Then ask "Approve this plan?" (don't quote this skill's rules to the user) with three options: **Approve and run**, **Edit the spec**, and **Just write the plan, don't run yet**.

## Step 3: execute

Run from the workspace root. Each command prints its stage status. `simulate` also creates `study/<name>/` from the template if needed (it never overwrites a study) and prints `run dir: <path>`. Use that path in the later commands.

```bash
"$EPIC_RUN" simulate <name> --gun <particle> --momentum <min>[:<max>] (--theta <min>:<max> | --eta=<min>:<max>) \
    [--phi <min>:<max>] [--multiplicity <m>] \
    --events <n> [--config <cfg>] [--seed <s>] --reconstruct
"$EPIC_RUN" simulate <name> --input '<hepmc3 file or root:// URL>' [--skip <k>] \
    --config epic_craterlake_<e>x<p> --events <n> --reconstruct
"$EPIC_RUN" simulate <name> --generate pythia8-dis --beams <e>x<p> [--q2-min <q2>] [--q2-max <q2>] \
    --events <n> --seed <s> --reconstruct   # config defaults to epic_craterlake_<e>x<p>
"$EPIC_RUN" reconstruct <run dir>     # only if simulate ran without --reconstruct
"$EPIC_RUN" analyze <run dir>
```

- **Units:** momentum is in GeV and angles in degrees. Give `--theta` or `--eta`; write a negative eta range as `--eta=-1:1`.
- **Seed:** always pass `--seed`. Use the user's seed, or pick a random integer from 1 to 900000000 (Pythia's limit) and show it in the plan. The dry run and the real run then use the same command, and the plan reproduces the run.
- **Before you ask for approval,** confirm the argv by prefixing the command with `EPIC_RUN_DRYRUN=1`. A dry run creates nothing and runs nothing.
- **Success:** each stage writes its own log (`simulate.log`, `reconstruct.log`). It succeeds only with exit code 0, an output file, and the requested number of events.
- **Run record:** `config.json` in the run folder records the image line, workspace tag, detector config, version and path, the seed, the input, and every stage's argv, times, exit code, event count and error-line count. Don't write or edit it by hand.
- **Generated events:** the `generate` stage writes `generator.cmnd` and `gen.hepmc` in the run folder, with a few extra events (Pythia occasionally gives up on one); npsim uses the first N. Pythia applies the EIC beam effects (crossing angle, divergence, energy spread, vertex spread), seeded by `--seed`, so separate runs are independent and can be merged. `reference/event-generators.md` has the details.
- **Expected `[error]` lines in reconstruct.log:** "No beam electrons/protons found" on gun events. On DIS at any proton energy except 130 GeV, "No matrix found with matching beam momentum": EICrecon 1.44 has no far-forward off-momentum matrix for that energy, so `ForwardOffM*` and `ReconstructedChargedLambdas` are missing. Say so if the user needs them (`docs/BUG.md`).
- **Analysis:** `analyze` writes `summary.json` and PNG plots: the generated |p|, the leading-track dp/p for a single-particle gun, and electron-method Q² against truth for DIS. Anything beyond that goes in a script in `study/<name>/`, run with `"$EPIC_RUN" exec 'python3 <script>'`. Use the patterns in `reference/analysis.md`.
- **On failure:** if a command exits non-zero, **stop**, report its last 20 lines and the run folder, and ask how to proceed. Don't retry silently.
- **Handoff:** write the `study/<name>/log.md` entry directly below its intro, with the time from `date -u '+%Y-%m-%d %H:%M'`. Add one line at the top of the workspace `log.md`. Update `result.md` only for a notable result, with the key numbers from `summary.json`.
- **Cost:** about 2.4 to 2.7 GB of memory, flat from 1 to 10 events. Check that `doctor` shows at least 3 GB free before running.

## Developer requests

When the user wants their own reconstruction code (a new collection, a histogram filled during reconstruction, an EICrecon plugin), a changed detector geometry, or a change to EICrecon's own code, read `develop.md` in this skill's folder (`$EPIC_ROOT/skills/epic/develop.md`) before Step 1. It adds the `dev` steps, `--plugins` and `--dev` to this flow; the gates stay the same. A build goes in the plan like any run.

## Feedback about the plugin

When epic-helper itself got in the way (a stage failed or refused something needed, you worked around it, a reference was wrong, or the user found it hard), read `feedback.md` in this skill's folder before offering to draft a GitHub issue. Offer at most once per session, and never send one without the user's approval of the exact draft.

## Step 4: final report

Write paths as plain text, not markdown links: some terminals (Codex) show only the link label.

```
Done.
- Study:  study/<name>
- Run:    <id>  (tag <tag>, <config>, seed <s>)
- Output: <run dir>/sim.edm4hep.root, reco.edm4eic.root, summary.json, *.png
- Record: <run dir>/config.json (exact commands, seed, image)
- Result: <one line from summary.json: median and sigma_68 (robust width), n; say if std differs much>
- Errors: <n> [error] lines in reconstruct.log; expected ones per reference/reconstruction-eicrecon.md
- Updated: <files touched>

Next: <one concrete suggestion, offered as something you can do for them, not a command for them to type>
Plugin feedback: <only on friction, per feedback.md: one line and the offer to draft an issue>
```
