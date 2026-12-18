# AGENTS.md: ePIC workspace

Rules for the agent (Claude Code or Codex) in an ePIC software workspace made by the `epic-helper` plugin. Only rules go here, and add new rules here too: `CLAUDE.md` is just the import `@AGENTS.md`, so both tools read this file.

## Where things live

- **Requests:** the `epic` skill handles every request: spec, plan, approval, run, report.
- **Commands:** `scripts/epic-run help`. That launcher always runs the newest installed plugin. From a study folder, use `../../scripts/epic-run`.
- **Pinned environment:** `.epic-workspace` records the image tag and the eic-shell this workspace uses. `scripts/epic-run info` shows both.
- **ePIC knowledge:** the plugin's `reference/` folder. Its path is on the `reference:` line of `scripts/epic-run paths`. Look facts up there rather than answering from memory, and cite the file.

## Layout

- `study/<name>/`: one folder per study (steering files, macros, analysis scripts), with its own `log.md` and `result.md`.
- `study/<name>/runs/<id>/`: the outputs and `config.json` of one run. These are gitignored.
- `scripts/epic-run`: the launcher.
- `.epic-workspace`: the tag and eic-shell pin. Never edit it by hand; use `scripts/epic-run init --tag <tag>`.
- `feedback/`: drafts of GitHub issues about the epic-helper plugin, written by `scripts/epic-run feedback`. Nothing in it is sent without the user's approval (`feedback --send`).
- `dev/`: the user's own code. `dev/plugins/<name>/` holds one EICrecon plugin (source plus `build/`); `dev/EICrecon_MY/plugins/` holds the installed `.so` files. `dev/epic/` is a local detector geometry (installed into `dev/epic/install/`), and `dev/checks/epic/` holds its overlap logs and display files. `dev/EICrecon/` is a local EICrecon (installed into `dev/EICrecon/install/`). `scripts/epic-run dev status` shows what is built and what is stale.

## Rules

1. **Everything goes through the wrapper.** Run container commands with `scripts/epic-run exec ...`. Never call `eic-shell`, `apptainer` or `docker` directly.
2. **Same tag throughout.** Results are reproducible only within one tag. Moving to a newer tag starts a new study or a clearly logged re-run.
3. **Run folders are immutable.** New analysis is a new script in `study/<name>/`.
4. **Small first.** A new configuration runs with 1 to 10 events before anything larger. Ask before a large-statistics run.
5. **Never commit** `runs/`, `*.root`, `*.hepmc*` or the eic-shell install.
6. **`dev/` belongs to the user.** Edit code there only when asked. Build with `scripts/epic-run dev build <name>` (or `dev build epic`, `dev build eicrecon`), never with cmake by hand, so the build stamp stays true. Never commit, push or open pull requests; suggest the git command and let the user run it.
7. **Keep the handoff documents current.** Every request gets an entry at the top of `study/<name>/log.md`. A notable result goes into `study/<name>/result.md`.
