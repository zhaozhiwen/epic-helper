# Developer requests: EICrecon plugins, local geometry, local EICrecon

Read this when the user wants their own EICrecon code ("add a collection of tracks above 2 GeV", "histogram something during reconstruction", "write an EICrecon plugin") a changed detector geometry ("move a layer", "check my geometry for overlaps"), or a change to EICrecon's own code ("change this algorithm", "use a different default in this factory"). The flow of `SKILL.md` still applies (Step 0 workspace check, plan, approval gate, report); this file adds the developer steps. Plugins are below; geometry is in "Local geometry"; changes to EICrecon itself are in "Local EICrecon". Prefer a plugin when the request only adds something (a collection, a histogram): it builds in 15 s instead of 11 min.

## Pick the starter

- **Processor** (`dev new-plugin <name>`): looks at every reconstructed event and fills histograms. For "plot / count / histogram X during reconstruction".
- **Factory** (`dev new-plugin <name> --factory`): makes a new collection from existing ones, with a run-time parameter. For "add a collection", "select particles that...", "a new reconstructed quantity".
- **Name:** a C++ identifier, `^[A-Za-z][A-Za-z0-9_]{0,63}$`, not the name of an image plugin (`dev build` refuses those).

## Steps

Steps 1 and 3 change the workspace, so they come after approval like any run. To check them while planning, prefix them with `EPIC_RUN_DRYRUN=1`: `dev new-plugin` and `dev build` then only print what they would do, and a dry run of `simulate ... --plugins <name>` prints the argv with a note that the plugin isn't built yet.

1. `"$EPIC_RUN" dev new-plugin <name> [--factory]` writes `dev/plugins/<name>/CMakeLists.txt` and `<name>.cc`. It prints the collection and parameter names for a factory.
2. Edit `<name>.cc` for what the user asked. Keep the starter's structure: the include path line in CMakeLists.txt, `SetDirectory` on histograms (processor), and `setSubsetCollection()` when the output points at existing objects (factory).
3. `"$EPIC_RUN" dev build <name>` (about 15 s). On failure it prints the last 30 lines; fix the code and build again. Never run cmake by hand: the build stamp is what lets a run trust the plugin.
4. Run with the plugin, in the same plan as any run:
   ```bash
   "$EPIC_RUN" simulate <study> ... --reconstruct --plugins <name>[,<name2>] \
       [--set <plugin>:<collection>:<param>=<value>] [--keep <collection>]
   "$EPIC_RUN" reconstruct <run dir> --plugins <name> ...   # a run simulated without --reconstruct
   ```
5. Read the result: a processor's histograms are in `<run dir>/hists.root`; a factory's collection is in `reco.edm4eic.root` only if named in `--keep`.

## Rules and traps (tell the user when one applies)

- **Stale builds are refused.** A run refuses a plugin whose source changed after `dev build`, or that was built for another tag. Rebuild, don't work around it. `"$EPIC_RUN" dev status` shows each plugin's state.
- **A run folder is reconstructed once.** To try a changed plugin, simulate a new run (10 gun events cost about 1.5 minutes).
- **Parameter keys start with the plugin name:** `--set <plugin>:<collection>:<param>=<value>`. A mistyped key makes eicrecon exit 1 with "appears to be unused. Possible typo?". epic-run refuses `--set` on the keys it owns (plugins, nthreads, jana:nevents, podio output, histsfile).
- **A factory's subset collection** stores only `<name>_objIdx`: read it with the podio reader (`from podio.reading import get_reader`), not plain uproot. `reference/data-model.md` has the pattern.
- **Provenance:** the reconstruct stage in `config.json` records each plugin's name, source hash, git commit (if any) and build time. Name that in the report.
- **Git:** `dev/` is the user's code. Never commit, push or open a pull request; suggest the command and let the user decide. Work meant for an upstream EICrecon pull request belongs against `main` with the nightly image, which this flow does not do yet: say so.

## Local geometry (dev/epic)

`dev get`, `dev build`, `dev overlaps` and `dev display` change or read the workspace, so they come after approval; `EPIC_RUN_DRYRUN=1` previews each.

1. `"$EPIC_RUN" dev get epic` clones eic/epic at the image's version into `dev/epic` (a shallow clone, seconds). `--ref <tag|branch>` or `--url https://<fork>` only when the user asks; another version may not build against the image.
2. Edit the compact XML under `dev/epic/compact/` (constants live in files such as `compact/tracking/definitions_craterlake.xml`; grep for the name).
3. `"$EPIC_RUN" dev build epic` (about 2 min with `-j 2`) installs into `dev/epic/install`. Never run cmake by hand.
4. `"$EPIC_RUN" dev overlaps --config <config>` before any physics run. Use the smallest config that holds the change (`epic_vertex_only`, about 30 s); the full detector takes long. In the plan, say that the check covers only that config (for example "vertex detector only") and that the full `epic_craterlake` check is separate. Overlaps make the run's results wrong: fix them first.
5. Run: `"$EPIC_RUN" simulate <study> ... --dev epic [--reconstruct]`. `reconstruct <run dir>` uses the same geometry by itself and refuses if `dev/epic` changed since that run was simulated.
6. `"$EPIC_RUN" dev display --config <config>` writes `dev/checks/epic/<config>.root` for the web geometry viewer (https://root.cern/js/latest/), when the user wants to look at the geometry.

- **Compare with the image:** the same `simulate` without `--dev epic` uses the image's geometry. Use the same seed for a direct comparison.
- **Record:** `config.json` holds `"geometry": "dev/epic"`, `detector.path` in `dev/epic/install`, and `local.epic` (source hash, git commit with `+dirty` for uncommitted edits, build time). Name them in the report.
- **Reconstruction uses the image's EICrecon** unless the run also has `--dev eicrecon`. A geometry change that EICrecon must know about (new readout, new detector) needs that.

## Local EICrecon (dev/EICrecon)

For changes to EICrecon's own code: an algorithm, a factory's default, a detector plugin. `EPIC_RUN_DRYRUN=1` previews each step.

1. `"$EPIC_RUN" dev get eicrecon` clones EICrecon at the image's version (`v<eicrecon --version>`) into `dev/EICrecon`.
2. Edit under `dev/EICrecon/src/`.
3. `"$EPIC_RUN" dev build eicrecon` (about 11 min with `-j 2`, 1.2 GB per compiler). A rebuild recompiles only what the edit touches: 9 s after a one-line change in `eicrecon.cc`, but an edit to a widely included header can take most of the full build. Say the time in the plan.
4. Run: `"$EPIC_RUN" simulate <study> ... --reconstruct --dev eicrecon` (or `--dev epic,eicrecon` with a local geometry), or `"$EPIC_RUN" reconstruct <run dir> --dev eicrecon` for a run simulated without reconstruction.

- **Not with `--plugins`:** plugins in `dev/plugins` are built against the image's EICrecon, so epic-run refuses them with `--dev eicrecon`. Put that code into `dev/EICrecon` instead.
- **Check it ran:** `reconstruct.log` names each plugin's path; with `--dev eicrecon` they load from `dev/EICrecon/install/lib/EICrecon/plugins`. The reconstruct stage in `config.json` records `local.eicrecon` (source hash, git commit with `+dirty`, build time).
- **Compare with the image:** the same run without `--dev eicrecon`, with the same seed.

## Plan and report additions

- Plan `Steps` line: `new-plugin <name> -> build -> simulate --reconstruct --plugins <name> -> analyze`.
- Plan `Cost` line: add about 15 s per plugin build; about 2 min and 110 MB of disk for `dev get` plus `dev build epic`, and 30 s for an overlap check of a small config; about 11 min and 210 MB for `dev get` plus `dev build eicrecon`.
- EICrecon plan `Steps` line: `get eicrecon -> edit <file> -> build eicrecon (~11 min) -> simulate --reconstruct --dev eicrecon -> analyze`.
- Geometry plan `Steps` line: `get epic -> edit <file> -> build epic -> overlaps <config> -> simulate --dev epic --reconstruct -> analyze`.
- Report: add `- Plugin: dev/plugins/<name> (source hash <h> in config.json)` and, for a processor, `- Histograms: <run dir>/hists.root`.
- The number the user asked for (for example selected out of total) is the study's result: put it in `result.md` as well as in the log.

Verified steps and measurements: `reference/reconstruction-eicrecon.md` (user plugin sections).
