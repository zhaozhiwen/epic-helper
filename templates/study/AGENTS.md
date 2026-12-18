# AGENTS.md: study

Rules for the agent inside one study folder (`study/<name>/`) of an ePIC workspace. The workspace rules in `../../AGENTS.md` apply too. From this folder the launcher is `../../scripts/epic-run`.

## Layout (flat)

- `log.md`: every request, plan, decision and outcome, newest first. The entry format is in the file.
- `result.md`: notable runs, with key numbers and plot paths.
- `runs/<id>/`: one run, made by `epic-run simulate`, with one stage after another (simulate, reconstruct, analyze).
  - Contents: `sim.edm4hep.root`, `reco.edm4eic.root`, `<stage>.log`, `summary.json`, the plots, and `config.json`. A run reconstructed with the user's plugins (`--plugins`) also has `hists.root`, their histograms.
  - `config.json` records the image, detector config and version, seed, and every stage's command, exit code and event count. A reconstruct stage with plugins also records each plugin's name, source hash and build time under `local`.
  - Never edit files in a run folder by hand. New analysis is a script in this folder.
  - `calibrations/`, `fieldmaps/` and `gdml/` are links that the geometry's file loader makes at run time. They point into the container, so they look broken on the host. Leave them alone.
- Steering files, macros and analysis scripts sit flat in this folder.
