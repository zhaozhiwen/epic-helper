# AGENTS.md

Maintainer rules for this repository. Edit `AGENTS.md`, which Codex reads. `CLAUDE.md` is the one-line import `@AGENTS.md` for Claude Code, both here and in `templates/`.

## What this is

`epic-helper` is a plugin for Claude Code and Codex CLI that helps ePIC (EIC) physics users run the ePIC software stack from plain language. It has one orchestrator skill, `skills/epic/`, which drives one wrapper, `scripts/epic-run`. `scripts/epic-run help` lists the subcommands. The plugin has no slash commands and no hooks.

**Read order for a code-writing task:**
1. `BUILD_LOG.md`: current state, locked decisions, history.
2. This file.
3. `PLAN.md`: phases and scope.

Open issues that no test catches yet go in `BACKLOG.md`; remove an item once it is fixed. These three files are the maintainer's local notes: they are gitignored, so a fresh clone does not have them. `README.md` is the short entry for users; `docs/usage.md` is the plugin manual and holds the full list of known limitations.

## Non-negotiables

1. **Single runtime seam.** Every command that runs in the container (npsim, ddsim, eicrecon, ROOT, python with ePIC packages) goes through `scripts/epic-run`. That script calls the official `eic-shell` launcher as `eic-shell -- <cmd>`. Nothing else may call `eic-shell`, `apptainer`, `singularity` or `docker`, including the skill.
2. **Pinned image, one source of truth.**
   - The default tag (`EIC_TAG`, for example `26.12.0-stable`) is set only in `scripts/epic-run`.
   - Each workspace records the tag it was initialized with in `.epic-workspace` and keeps it. A plugin update never silently moves a workspace to a new tag; `init --tag <tag>` does that on purpose.
   - Users get `nightly` only when they ask for it.
3. **The tag is pinned at install time.** eic-shell's runtime `--version` flag only works with cvmfs, and the Docker launcher lacks it. So `epic-run install` runs the official installer with `-p <prefix> -v <tag>`, one prefix per tag.
4. **Never touch the user's own eic-shell.** An existing install may be reused only through `init --eic-shell <path>`, read-only. Never run the installer into a directory this plugin did not create.
5. **Downloads above 1 GB need explicit approval.** Without cvmfs the installer pulls and builds the full image (measured: 5 GB download, 25 GB temporary space, 15 GB kept, 30 min). `install` refuses that case unless it gets `--allow-download`, and the skill asks the user before passing it. Download the installer to a file and read it before running it; never `curl | bash`.
6. **Fresh-clone reproducibility.** Every command works after `git clone` on a host with apptainer (or Docker) and bash. Nothing relies on the maintainer's `$HOME` or on absolute paths.
7. **No leakage.** Committed files contain no lab-internal hostnames, home paths, tokens or personal email. Public ePIC URLs are fine: eic.github.io, get.epic-eic.org, github.com/eic, and the public xrootd and cvmfs paths.
8. **Idempotent operations.** Running anything twice must not corrupt state. `init` skips files that already exist unless given `--force`, and `install` skips a prefix that already has `eic-shell`.
9. **Verify against the live image.** A command copied from a tutorial goes into the skill only after it has been run, or found on disk, in the pinned image. A reference digest may also hold commands not yet checked, but each item carries its status (verified, on disk, unverified, stale), and every digest records its source date and the date we read it.

## Naming

- Plugin and repo name: `epic-helper` (kebab-case), the same on Claude Code and Codex.
- Manifests: `.claude-plugin/plugin.json` and `.codex-plugin/plugin.json`, with the same `name` and `version` in both.
- Marketplaces: `.claude-plugin/marketplace.json`, plus `.agents/plugins/marketplace.json` for Codex discovery. Codex finds the plugin through `plugins/epic-helper -> ..`.
- Workflow skill: `skills/epic/`, the only one. Reference material belongs in `reference/`, not in more skills.
- Workspace marker: `.epic-workspace`, made of `key=value` lines (`tag`, `eic_shell`).
- Study folders: `study/<name>/`, where the name matches `^[A-Za-z0-9_][A-Za-z0-9._-]{0,63}$`.
- Run IDs: `YYYYMMDD-HHMMSS-<6char>` (UTC).

## Directory convention

- `scripts/`: the runtime wrapper (`epic-run`), plus `epic_stage.py`, which runs inside the container and is fed on stdin, and `epic_feedback.py`, which writes and checks feedback drafts on the host. There is no `bin/`.
- `skills/epic/`: the orchestrator skill.
- `templates/`: files `init` copies into a workspace. `templates/study/` is the skeleton for each study; `templates/dev/` holds the plugin starters `dev new-plugin` fills in.
- `reference/`: dated digests of ePIC docs and tutorials. Start from `reference/README.md`, which is the index.
- `tests/`: lints and tiered tests. `tests/README.md` explains each tier.
- `.github/ISSUE_TEMPLATE/agent-feedback.md`: the issue template that `epic-run feedback --send` links to. It is a template, not CI.
- `docs/`: the user-facing design doc, guide and plugin manual (`usage.md`), plus `docs/BUG.md`, the one place to record upstream bugs (ePIC software or documentation), each with status, reproduction and workaround.

## Tests

- **Quick test** (`tests/quick-test.sh`): runs without a container in seconds. It covers the lints, `bash -n`, and init/exec against a stub eic-shell. Run it after any change to `scripts/`, `templates/`, `skills/` or `tests/`.
- **Dev eic-shell:** this repo builds the plugin; it does not use it. Container tests reuse a dev install, `templates/eic-shell/<tag>/`, which is gitignored and made once by `tests/dev-eic-shell.sh` (cvmfs links only), through `init --eic-shell`.
  - Nothing in development installs into the real `~/.claude` or `~/.codex` plugin data dir.
  - The real `install` path is tested only in sandboxes with a fake HOME (`install-test.sh`, `agent-test.sh`).
- **Container test** (`tests/quick-test.sh --container`): runs the real `init` (with the dev eic-shell), `smoke`, `exec` and `shell` in a temp workspace.
  - It needs cvmfs and apptainer. Run it after changes to `install`, `exec` or `smoke`.
  - Heavy steps run under `nice -n 19` with a `MemoryMax` taken from `free -g`: the available memory minus 4 GB.
- **Chain test** (`tests/chain-test.sh`): runs a real `simulate --reconstruct` and `analyze` on 1 pi+ event, then checks `config.json`; then two generated Pythia 8 DIS runs (`--generate`), which must differ in beam effects.
  - It takes about 4 minutes and needs about 3 GB of memory. It runs under a systemd `MemoryMax` scope when one is available.
  - Run it after changes to `scripts/epic_stage.py` or the stage front end.
- **Dev chain test** (`tests/dev-chain-test.sh`): real user plugins (processor and factory) built with `dev build` and run through `simulate --reconstruct --plugins`. About 2 minutes, 3 GB. Run it after changes to `dev`, the plugin options, or `templates/dev/`.
- **Geo chain test** (`tests/geo-chain-test.sh`): a real `dev get epic` and `dev build epic`, overlaps, `simulate --dev epic --reconstruct`, and a geometry edit whose effect on the hits is checked. About 6 minutes, 3 GB, network. Run it after changes to the `dev/epic` code, the local prelude, or `--dev`.
- **Reco chain test** (`tests/reco-chain-test.sh`): a real `dev get eicrecon` and `dev build eicrecon`, `simulate --reconstruct --dev eicrecon`, and a marker added to eicrecon's `main()` that must show up after a rebuild. About 16 minutes (an 11-min build), 3 GB, network. Run it on request, or after changes to the `dev/EICrecon` code or its prelude.
- **Install test** (`tests/install-test.sh`): the real `claude plugin` and `codex plugin` install of the working tree, in a sandbox with a fake HOME, then the installed plugin is driven without a model.
  - It needs cvmfs and network access, and takes about 2 minutes.
  - Run it after changes to manifests, the launcher, `init`, or file layout. After a push, `--from-github` checks the published repository the same way.
- **Agent test** (`tests/agent-test.sh`): a real session for each tool, driven by a subagent playing a new user. It costs model calls and carries the login over.
  - Run it when `skills/` or the flow changes, one tool at a time.
- **Never run full statistics without asking.** A new workflow is tested with 1 to 10 events first; the wrapper itself refuses more than 1000 events without `--large`.

## Pre-publish checks

- `git grep -nE "/home/|jlab\.org|bnl\.gov" -- ':!reference/'` returns nothing that breaks non-negotiable 7.
- `scripts/epic-run info` prints the same tag that README claims.
- `tests/quick-test.sh` passes. `tests/quick-test.sh --container` passes on a host with cvmfs.
- Both manifests have the same, bumped version. `LICENSE` is present.

## Style

- English only. Lead with the conclusion.
- No comments in code unless the *why* is non-obvious.
- Keep the skill tight. A section longer than about 40 lines is probably two things.
- No backwards-compatibility shims or speculative features. The plugin has no users yet.
