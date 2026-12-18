# Reconstruction with EICrecon: digest

- **Sources:**
  - https://eic.github.io/tutorial-jana2/ (episode 02 dated 2026-11-24; the others 2026-07-10)
  - https://eic.github.io/tutorial-reconstruction-algorithms (2026-07 to 2026-09)
  - https://eic.github.io/tutorial-analysis/04-full_chain_analysis.html
- **Read:** 2026-12-16
- **Checked against:** `eic_xl:26.12.0-stable` through `epic-run exec`

## Verified run (2026-12-16)

```
eicrecon -Pnthreads=1 -Pjana:nevents=1 -Ppodio:output_file=pi_5GeV_barrel.eicrecon.edm4eic.root pi_5GeV_barrel.edm4hep.root
```

- **verified (run):** on events from an npsim particle-gun file, with a single thread:
  - 1 event: **36 s**, **2.6 GB** peak RSS, 2.2 MB output.
  - 10 events: **27 s** (warm cache), still **2.6 GB**, 5.3 MB output.
  - The output tree `events` holds 449 collections (1477 top-level branches, 7961 counting every field).
- **verified (run):** on NC DIS 10x100 (10 events from the streamed HepMC3 file, `DETECTOR_CONFIG=epic_craterlake_10x100`, which eicrecon picks up from the environment): **31 s**, **2.7 GB**, 8.3 MB output.
- **verified (run), expected noise on DIS 10x100:** `ForwardOffMRecParticles` logs `No matrix found with matching beam momentum` in every event, and the off-momentum and Lambda collections that depend on it are left out. Electron-side and central reconstruction are not affected. Cause (EICrecon v1.44.0 source, `src/detectors/FOFFMTRK/FOFFMTRK.cc`, read 2026-12-18): the off-momentum factory has a transfer matrix only for 130 GeV protons, and it matches the beam proton's pz within 5 %. Every other proton energy (41, 100, 250, 275 GeV) gets this error, campaign files included; the Roman pots (RPOTS) have 41, 100, 130 and 275. See `../docs/BUG.md` entry 7.
- **verified (run), expected noise:** with a particle gun, the output contains `[error] No beam electrons found` and `No beam protons found` (from the low-Q² tagger, Roman pots and off-momentum factories). These are harmless for gun events, which have no beam particles. Those far-forward collections are simply left out.
- **Environment:** eicrecon, like npsim, needs the epic libraries on `LD_LIBRARY_PATH`, which a plain `eic-shell` loses (`tutorial-setting-up-environment.md`). It was run here only through `epic-run exec`, which restores them.

## Options (`-P<prefix>:<name>=<value>`)

- **verified (run):**
  - `-Ppodio:output_file=<file>` sets the output file. Without it, the tutorial says no output file is written.
  - `-Pjana:nevents=<n>` sets the number of events.
  - `-Pnthreads=<n>` sets the number of threads.
- **verified (run), in the plugin work below:**
  - `-Ppodio:output_collections=A,B` writes only those collections. It *replaces* the default list.
  - `-Pplugins=a,b` loads plugins.
  - `eicrecon -c` lists every parameter with its exact key.
- **unverified (tutorial):**
  - `-Pdd4hep:xml_files=<config>.xml` sets the geometry, which otherwise comes from `DETECTOR_CONFIG`.
  - `-Pjana:loglevel=debug` turns on debug logging.
  - `eicrecon -L` lists the factories and collections.

## Stale or outdated

- **stale (the tutorial says so itself):** `eicmkplugin.py` is no longer shipped, and it is missing from `/opt/local/bin` in 26.12.0. jana2 episodes 03 and 04 are marked as an outdated view.
- **stale:** the full-chain example uses `npsim` output `output.edm4hep.root` but has `eicrecon` read `sim_output.edm4hep.root`, a mismatch in the tutorial itself.
- **verified (on disk):** `eicrecon-this.sh` is at `/opt/local/bin/eicrecon-this.sh`. Users who run the image's eicrecon don't need it.

## Local build from source (verified, 2026-12-17)

```bash
git clone --branch v1.44.0 https://github.com/eic/EICrecon && cd EICrecon    # the version in the image
cmake -B build -S . -DCMAKE_INSTALL_PREFIX=install
cmake --build build -j2
cmake --install build
source install/bin/eicrecon-this.sh
```

- **verified (run):** inside `eic_xl:26.12.0-stable`, under a 3 GB cap:
  - configure took 12 s;
  - the build took **10 min 48 s** with `-j2`, and the largest compiler process peaked at 1.2 GB;
  - the build tree is 151 MB and the install tree 56 MB.
- **verified (run):** after `source install/bin/eicrecon-this.sh`, `eicrecon` resolves to `install/bin/eicrecon`, and all 40 plugins load from `install/lib/EICrecon/plugins`. 10 gun events reconstructed in 27 s at 2.6 GB, the same as the image's eicrecon.
- **Through the plugin (2026-12-18):** `epic-run dev get eicrecon` clones `v<eicrecon --version>` (v1.44.0), `dev build eicrecon` builds it (645 s with `-j2`), and `simulate --reconstruct --dev eicrecon` or `reconstruct <run> --dev eicrecon` runs it. `tests/reco-chain-test.sh` checks this end to end: every plugin in `reconstruct.log` loads from `dev/EICrecon/install/lib/EICrecon/plugins`; a line added to `main()` in `src/utilities/eicrecon/eicrecon.cc` is refused until rebuilt, then printed; the rebuild after that one-line edit took 9 s.
- **stale:** the jana2 tutorial's `source bin/eicrecon-this.sh`, without an install prefix. With the README's `-DCMAKE_INSTALL_PREFIX=install`, the script is `install/bin/eicrecon-this.sh`.
- **verified (run), user plugin:** a standalone plugin builds against the image's EICrecon, with no source build: a `JEventProcessor` reading `ReconstructedChargedParticles` and filling a TH1 through `RootFile_service`. The code is in `docs/epic-software-guide.md` section 5b.
  - **CMake:** `find_package(EICrecon)` sets `USER_PLUGIN_OUTPUT_DIRECTORY` to `$EICrecon_MY/plugins`, which `cmake --install` uses. That is why `EICrecon_MY` must be set before cmake.
  - **Include path:** the EICrecon headers are under `${EICrecon_INCLUDE_DIR}/EICrecon` (for example `services/rootfile/RootFile_service.h`), and none of the plugin's linked targets supplies that path, so add it yourself.
  - **Timing:** configure took 8 s and the build 7 s, peaking at 0.47 GB.
  - **Listing and loading:** `--list-available-plugins` lists `myPlugin`. `-Pplugins=myPlugin` loads it from `$EICrecon_MY/plugins`.
  - **Must be named:** the code that auto-loads plugins found in `$EICrecon_MY` is commented out in `eicrecon_cli.cc`, so a plugin there only loads when named in `-Pplugins`.
  - **Result:** 10 events took 29 s at 2.6 GB. `hists.root` held `myPlugin_p` with 10 entries and a mean of 5.02 GeV, for a 5 GeV pi+ gun.
- **verified (run), user factory plugin:** a `JOmniFactory` that makes a new collection.
  - **Code:** `HighMomentum_factory` reads `ReconstructedChargedParticles` and writes the subset collection `MyHighMomentumParticles`, keeping particles with p > `pMin`. Its config struct is `{ double pMin = 1.0; }`.
  - **Registration:** `JOmniFactoryGeneratorT<...>("MyHighMomentumParticles", {inputs}, {outputs}, {.pMin = 1.0}, app)`.
  - **Build:** it builds against the image's EICrecon like the processor plugin, linking `spdlog::spdlog` as well. It uses the headers `extensions/jana/JOmniFactory.h` and `JOmniFactoryGeneratorT.h`.
  - **Output:** the new collection reaches the podio output once it is listed in `-Ppodio:output_collections`.
  - **Result:** on 10 pi+ at 5 GeV, the default cut kept 10 of 10 particles. `pMin=5.0` kept 6, and the lowest selected momentum was 5.011 GeV.
  - **The parameter key starts with the plugin name:** it is `-PmyFactoryPlugin:MyHighMomentumParticles:pMin=5.0`, not `-PMyHighMomentumParticles:pMin`.
  - **A mistyped key stops the run:** eicrecon prints `[error] Parameter '...' appears to be unused. Possible typo?` and exits with code 1. `eicrecon -c` (or the parameter table in the log) shows the exact key.
  - **Every unused parameter is fatal, not only typos.** `eicrecon_cli.cc` sets `jana:parameter_strictness=2` unless you set it yourself. So `-Phistsfile=...` with no plugin that opens the histogram file (a factory alone, for example) also exits 1 (verified). The histogram file's default name is `eicrecon.root`, and it is created only when some plugin asks for it; `epic-run` leaves `histsfile` unset and renames that file to `hists.root`.
