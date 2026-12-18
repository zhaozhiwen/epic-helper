# AGENTS.md: study

Rules for the agent inside one study folder (`study/<name>/`) of an ePIC workspace. The workspace rules in `../../AGENTS.md` apply too. From this folder the launcher is `../../scripts/epic-run`.

## Layout (flat)

- `log.md`: every request, plan, decision and outcome, newest first. The entry format is in the file.
- `result.md`: notable runs, with key numbers and plot paths.
- `runs/<id>/`: one run, made by `epic-run simulate`, with one stage after another (simulate, reconstruct, analyze).
  - Contents: `sim.edm4hep.root`, `reco.edm4eic.root`, `<stage>.log`, `summary.json`, the plots, and `config.json`. A run with `--generate` also has `generator.cmnd` (the Pythia steering) and `gen.hepmc` (the events). A run reconstructed with the user's plugins (`--plugins`) also has `hists.root`, their histograms.
  - `config.json` records the image, detector config and version, seed, and every stage's command, exit code and event count. `geometry` says whether the run used the image or `dev/epic`. With `dev/epic`, the top-level `local.epic` records its source hash, git commit and build time; the reconstruct stage's own `local` records `eicrecon` (with `--dev eicrecon`) or each plugin the same way.
  - Never edit files in a run folder by hand. New analysis is a script in this folder.
  - `calibrations/`, `fieldmaps/` and `gdml/` are links that the geometry's file loader makes at run time. They point into the container, so they look broken on the host. Leave them alone.
- Steering files, macros and analysis scripts sit flat in this folder.
