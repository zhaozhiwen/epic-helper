# epic-helper

`epic-helper` is a plugin for Claude Code and Codex CLI. It helps ePIC (EIC) physics users set up and run the ePIC software stack by asking in plain language. One skill (`epic`) drives one wrapper (`scripts/epic-run`), which runs everything through the official `eic-shell`, pinned to one stable image tag.

**Status: v0.0.1.** Environment setup, plus simulation, reconstruction and analysis (npsim → eicrecon → summary plots), all checked against `eic_xl:26.12.0-stable`.

## Requirements

- Linux with apptainer or singularity, and ideally `/cvmfs`, which avoids a download of about 13 GB.
- bash and curl. Python 3 with PyYAML is needed only to run the tests.

## Install

Claude Code:

```
/plugin marketplace add <path-or-git-url-of-this-repo>
/plugin install epic-helper@epic-helper
```

Codex CLI:

```
codex plugin marketplace add <path-or-git-url-of-this-repo>
codex plugin add epic-helper@epic-helper
```

On Codex, apptainer can't run inside Codex's sandbox, and `init` writes to the plugin's data folder and fetches the official installer. So Codex must be able to ask before running `epic-run` outside its sandbox. If it doesn't ask (setup fails with "Read-only file system", "Could not resolve host" or "operation not permitted"), type `/permissions`, choose **Ask for approval**, then say `continue`. Expect one approval prompt for each container command.

The repo is not published yet, so for now use a local path.

## First use

In an empty folder, start the agent and ask it: "set up ePIC software here". The skill runs `doctor`, then `init`, then `smoke`:
- `init` installs eic-shell pinned to `eic_xl:26.12.0-stable` into the plugin's data folder.
- It writes the workspace files, including `scripts/epic-run`.
- `smoke` checks that npsim, ddsim, eicrecon and the detector geometry are available inside the container.

You can also run the wrapper directly:

```
scripts/epic-run doctor     # host check, needs no container
scripts/epic-run info       # the pinned tag and the eic-shell in use
scripts/epic-run exec 'npsim --help | head'
scripts/epic-run shell      # interactive eic-shell (with the detector libraries restored)
scripts/epic-run simulate pigun --gun pi+ --momentum 5 --theta 80:100 --events 10 --reconstruct
scripts/epic-run simulate dis --generate pythia8-dis --beams 10x100 --events 10 --seed 42 --reconstruct
scripts/epic-run analyze study/pigun/runs/<id>     # summary.json + PNG plots
```

Each run folder, `study/<name>/runs/<id>/`, holds:
- the outputs (`sim.edm4hep.root` and `reco.edm4eic.root`) and one log per stage;
- `config.json`, which records the image, detector config and version, seed and exact commands.

### Your own EICrecon plugin

Ask the agent, for example, "add a collection of charged particles above 2 GeV" or "histogram the track momentum during reconstruction". It writes and builds a plugin under `dev/plugins/<name>/`, then runs reconstruction with it. By hand:

```
scripts/epic-run dev new-plugin myfilter --factory   # or without --factory: an analysis processor
scripts/epic-run dev build myfilter                  # ~15 s, against the image's EICrecon
scripts/epic-run simulate pigun --gun pi+ --momentum 1:10 --theta 80:100 --events 10 --reconstruct \
    --plugins myfilter --set myfilter:myfilterHighMomentumParticles:pMin=2 --keep myfilterHighMomentumParticles
scripts/epic-run dev status                          # ready, not built, or stale
```

A run refuses a plugin that changed after its last build or was built for another tag, and `config.json` records each plugin's source hash.

### Your own detector geometry

Ask, for example, "move the first vertex layer to 40 mm, check overlaps and compare with the default". By hand:

```
scripts/epic-run dev get epic                         # clone eic/epic at the image's version into dev/epic
# edit dev/epic/compact/...
scripts/epic-run dev build epic                       # ~2 min, installs into dev/epic/install
scripts/epic-run dev overlaps --config epic_vertex_only
scripts/epic-run simulate vtx --gun pi+ --momentum 5 --eta=-0.2:0.2 --events 10 --reconstruct --dev epic
scripts/epic-run dev display --config epic_vertex_only   # a .root file for the web geometry viewer
```

A run refuses a `dev/epic` that changed after its last build, `reconstruct <run>` refuses one changed since that run was simulated, and `config.json` records the geometry's source hash and git commit. Reconstruction uses the image's EICrecon unless you also pass `--dev eicrecon`.

### Changes to EICrecon itself

```
scripts/epic-run dev get eicrecon                     # clone EICrecon at the image's version into dev/EICrecon
# edit dev/EICrecon/src/...
scripts/epic-run dev build eicrecon                   # ~11 min with -j 2; rebuilds are faster
scripts/epic-run simulate reco --gun pi+ --momentum 5 --theta 80:100 --events 10 --reconstruct --dev eicrecon
scripts/epic-run reconstruct study/reco/runs/<id> --dev eicrecon   # a run simulated without --reconstruct
```

A stale `dev/EICrecon` is refused, the reconstruct stage in `config.json` records its source hash and git commit, and plugins from `dev/plugins` (built against the image's EICrecon) cannot be combined with it.

## Feedback

When the plugin gets in your way, the agent may offer, at most once per session, to draft an issue for this repository. `scripts/epic-run feedback [<run dir>]` writes the draft to `feedback/` in your workspace. It holds versions, the run's stages and error lines, with paths, host and user names and emails replaced. You see the whole draft first; only with your approval does `feedback --send` file it (with `gh` if you are logged in, otherwise as a link you open and submit yourself). Data and results are never included.

## Why a pinned stable tag

`eic-shell` installs **nightly** by default. A nightly image changes every day, so a result made with it cannot be reproduced next month. Each workspace therefore records the tag it was set up with and keeps it. To move a workspace to a new tag, run `scripts/epic-run init --tag <tag>`; developers can pass `--tag nightly`.

## Learn the ePIC software

`docs/epic-software-guide.md` explains the ePIC software for users and developers:
- which repositories make up the stack and how they fit together;
- what an image tag pins;
- how to run a study by hand;
- how to change the geometry, the reconstruction or the data model.

## Known limitations

- Only Linux with apptainer and cvmfs has been tested. On macOS (Docker), or without cvmfs, `doctor` reports the situation, but those paths are untested.
- Full-detector simulation needs about 2.5 GB of memory. The first run after a reboot takes a few minutes longer while cvmfs fills its cache.
- `analyze` gives a fixed short summary (median, a robust width `sigma_68`, and outlier counts) and overwrites its own `summary.json` and plots when re-run. For custom analysis, write a script and run it with `scripts/epic-run exec`.
- The seed is recorded in `config.json`, but nobody has yet checked that two runs with the same seed produce identical output.
- A plain `eic-shell` loses the epic detector libraries. This was verified on 26.12.0-stable, 26.09.0-stable and nightly, and tags from 26.06 have the same scripts. This plugin restores them; see `docs/BUG.md`.
- Developer workflows: user EICrecon plugins, a local detector geometry and a local EICrecon work. A user plugin built against a local EICrecon is not supported; EDM4eic (data model) changes are by hand only (`docs/epic-software-guide.md` section 5c).
- `simulate --generate` covers Pythia 8 NC DIS (LO, no QED radiation) at 5x41, 5x100, 10x100, 10x275 and 18x275 only. For other processes, use campaign files or generate HepMC3 yourself (guide section 4d).
- At proton energies other than 130 GeV, EICrecon 1.44 leaves out the far-forward off-momentum and Lambda collections (`docs/BUG.md` entry 7).
- A run folder is reconstructed once, so trying a changed plugin means simulating a new run. This is by design: every run is self-contained and reproducible from its own `config.json`.
