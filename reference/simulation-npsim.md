# Simulation with npsim/ddsim: digest

- **Source:** https://eic.github.io/tutorial-simulations-using-npsim-and-geant4/ (episodes 01 and 02 dated 2026-07-10)
- **Also:** https://eic.github.io/tutorial-analysis/04-full_chain_analysis.html (dated 2026-07-10)
- **Read:** 2026-12-16
- **Checked against:** `eic_xl:26.12.0-stable` through `epic-run exec`

## ddsim versus npsim

- **verified (run):** `npsim` takes the same options as `ddsim` (`--compactFile`, `--inputFiles`, `--outputFile`, `-N`/`--numberOfEvents`, `-G` and the `--gun.*` options).
  - npsim (`/opt/local/bin/npsim.py`) adds optical-photon physics for the Cherenkov detectors and DRICH filters.
  - The tutorial notes that it runs slower than ddsim.
- **verified (`--help`):** the gun options are `--gun.particle`, `--gun.momentumMin` and `--gun.momentumMax`, `--gun.thetaMin` and `--gun.thetaMax`, `--gun.phiMin` and `--gun.phiMax`, `--gun.multiplicity`, `--gun.position`, `--gun.direction`, and `--gun.distribution {uniform,cos(theta),eta,pseudorapidity,ffbar}`.
  - The tutorial advises against `--gun.energy`; set the momentum instead.
  - **verified (run), gotcha:** `--gun.thetaMin/Max` without `--gun.distribution` fails with `FATAL Unknown distribution density: None`. Always pass a distribution.
  - Units go inside quotes, for example `"5*GeV"` or `"80*deg"`.

## Verified single-particle run (2026-12-16)

```
npsim --compactFile $DETECTOR_PATH/$DETECTOR_CONFIG.xml -G --gun.particle "pi+" \
  --gun.momentumMin "5*GeV" --gun.momentumMax "5*GeV" --gun.thetaMin "80*deg" --gun.thetaMax "100*deg" \
  --gun.distribution uniform -N 1 --outputFile pi_5GeV_barrel.edm4hep.root
```

- **verified (run):** with full `epic.xml`, run under a 3 GB cap:
  - 1 event with a cold cvmfs cache: **2 min 21 s** wall time, **2.4 GB** peak RSS, 279 KB output.
  - 10 events with a warm cache: **58 s** wall time, still **2.4 GB** peak RSS, 885 KB output.
  - So memory does not grow with event count, and start-up dominates small runs. That second point is inferred, not measured directly.
- **verified (run):** the run creates `calibrations/`, `fieldmaps/` and `gdml/` in the working directory. They hold only symlinks into the image (created by epic's FileLoader) and take a few KB.
- **verified (run), gotcha:** a plain `eic-shell -- npsim ...` fails with `Failed to locate plugin epic_FileLoader`. The epic libraries are missing from `LD_LIBRARY_PATH` because `/etc/eic-env.sh` is sourced twice. This is true for every tag from 26.06 to 26.12 and for nightly.
  - `epic-run exec` re-sources `thisepic.sh`, which fixes it.
  - **verified (run):** a plain interactive `eic-shell` loses the libraries too. `epic-run shell` restores them; in a bare `eic-shell`, run `source $DETECTOR_PATH/../../bin/thisepic.sh $DETECTOR_CONFIG` first. This is probably why the tutorials tell you to source `thisepic.sh` (inferred).
  - **Scope:** checked at run time on 26.12.0-stable, 26.09.0-stable and nightly. The other tags from 26.06 on have the same scripts on disk.
- **stale:** the tutorial runs `source /opt/detector/epic-main/bin/thisepic.sh`. That loads **main** geometry, not the pinned release. Use the release that comes with the image (`epic-run exec` does this).

## Detector configurations

- **verified (on disk):** `$DETECTOR_PATH` holds 78 XML files.
  - `epic.xml` is the default config.
  - `epic_craterlake.xml` is the one used in campaigns.
  - There are beam-specific variants such as `epic_craterlake_18x275.xml`, `epic_craterlake_10x100.xml` and `epic_craterlake_5x41.xml`.
  - There are subsystem-only configs such as `epic_calorimeters.xml` and `epic_bhcal.xml`.
- **verified (on disk):** `epic_craterlake.xml` is `epic.xml` plus two includes: `compact/hcal/barrel_flux_return.xml` and `compact/hcal/forward_endcap_flux.xml`. Campaigns use craterlake, so use it when comparing with campaign files.
- **verified (run, 2026-12-17):** a subsystem-only config is much cheaper: `epic_vertex_only` ran 10 pi+ in 5 s at 0.84 GB, against about 1 min and 2.4 GB for the full detector (`geometry-development.md`).

## Physics events (HepMC3 input)

- **verified (run, 2026-12-16):** streaming HepMC3 input from xrootd. Only the events requested are read, so the 1.35 GB file is not downloaded.
  ```
  export DETECTOR_CONFIG=epic_craterlake_10x100
  npsim --compactFile $DETECTOR_PATH/$DETECTOR_CONFIG.xml -N 10 \
    --inputFiles "root://dtn2304.jlab.org:8443//jlab-osdf-ro/eic/EPIC/cache//EVGEN/DIS/NC/10x100/minQ2=1/pythia8NCDIS_10x100_minQ2=1_beamEffects_xAngle=-0.025_hiDiv_1.hepmc3.tree.root" \
    --outputFile dis_10x100.edm4hep.root
  ```
  - 10 NC DIS events took **1 min 27 s** and peaked at **2.5 GB**, giving a 13 MB output.
  - The input URL came from `rucio replica list` (see `file-access.md`).
  - Use the beam-matched config (`epic_craterlake_<e>x<p>.xml`) for physics events.
- **verified (run):** set `DETECTOR_CONFIG` once, before both steps. npsim reads it through `--compactFile $DETECTOR_PATH/$DETECTOR_CONFIG.xml`, and eicrecon reads it directly; its log shows `loading geometry file: .../epic_craterlake_10x100.xml`. Both steps then use the same geometry.
- **stale?:** the tutorial's `root://dtn-eic.jlab.org//work/eic2/EPIC/Tutorials/...` and `/volatile/eic/EPIC/Tutorials/...` paths have not been checked. The JLab cache path above is the one that works now.
- **verified (run, 2026-12-17):** the afterburner (`abconv`) applies beam effects to generator output, and npsim reads its HepMC3 output. Pass `-f hepmc3 --plot-off`: the image defaults to `treeroot`, and the validation plots need more than 2.6 GB. Details are in `event-generators.md`.

## Verified through `epic-run simulate` (2026-12-16)

- **Gun:** `--gun pi- --momentum 1:10 --eta=-1:1 --phi 0:90 --multiplicity 2` produced 2 generated pi- with p = 9.14 and 4.49 GeV, eta = -0.29 and -0.50, and phi = 75.7° and 29.5°, all inside the requested ranges.
- **HepMC3:** `--skip 5 --events 1` gave the 6th event of the file (truth Q² = 1.04, identical to event 6 of an unskipped run).
- **Bad config:** `--config nonexistent` is rejected before npsim starts, and the empty run folder is removed.
- **Reproducible (2026-12-18):** two runs of `simulate seedchk --gun pi+ --momentum 5 --theta 80:100 --events 1 --seed 7 --reconstruct` gave identical `sim.edm4hep.root` (585 branches) and `reco.edm4eic.root` (7959 branches), apart from `EventHeader.timeStamp`. Generated events are reproducible from the seed too (`event-generators.md`).

## Output

- **verified (run):** EDM4hep ROOT output with tree `events`. Collections include `MCParticles` (fields `PDG`, `generatorStatus`, `momentum.x/y/z`) and `*Hits` per subsystem.
