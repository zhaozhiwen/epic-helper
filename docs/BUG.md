# Upstream bugs

Bugs found in the ePIC software stack and its documentation while building epic-helper. None has been reported upstream: reporting is the maintainer's decision. Each entry gives the status, a reproduction, the root cause when known, and the workaround epic-helper uses.

| # | Bug | Upstream repo | Status |
|---|-----|---------------|--------|
| 1 | [The second sourcing of `/etc/eic-env.sh` drops the epic libraries](#1-the-second-sourcing-of-etceic-envsh-drops-the-epic-libraries) | eic/containers | open, not reported; worked around |
| 2 | [Broken pages on eic.github.io](#2-broken-pages-on-eicgithubio) | eic/eic.github.io | open, not reported |
| 3 | [The FAQ's decay recipe uses `--macroFile`, which silently ignores it](#3-the-faqs-decay-recipe-uses---macrofile-which-silently-ignores-it) | eic/eic.github.io | open, not reported |
| 4 | [`Herwig` in the image cannot find `libThePEG.so.30`](#4-herwig-in-the-image-cannot-find-libthepegso30) | eic/containers | open, not reported; workaround |
| 5 | [`abconv` validation plots need more than 2.6 GB](#5-abconv-validation-plots-need-more-than-26-gb) | eic/afterburner | open, not reported; workaround |
| 6 | [`abconv` in the image has no `--seed` and repeats one random sequence](#6-abconv-in-the-image-has-no---seed-and-repeats-one-random-sequence) | eic/afterburner, eic/containers | open, not reported; documented |
| 7 | [Far-forward off-momentum reconstruction works only for 130 GeV protons](#7-far-forward-off-momentum-reconstruction-works-only-for-130-gev-protons) | eic/EICrecon | open, not reported; documented |
| 8 | [Without cvmfs, the installer's prebuilt-image download always fails](#8-without-cvmfs-the-installers-prebuilt-image-download-always-fails) | eic/eic-shell | open, not reported; documented |

## 1. The second sourcing of `/etc/eic-env.sh` drops the epic libraries

- **Status:** open and not reported upstream yet. Reporting is the maintainer's decision. The suggested target repository is eic/containers.
- **Found:** 2026-12-16, while checking `npsim` in `eic_xl:26.12.0-stable` through `eic-shell`.
- **Host:** Linux, apptainer 1.5.4, image from cvmfs (`/cvmfs/singularity.opensciencegrid.org/eicweb/eic_xl:<tag>`).

### Symptom

In a plain `eic-shell` (interactive, or `eic-shell -- <cmd>`), full ePIC simulation fails as soon as the geometry is loaded:

```
PluginService    ERROR Factory requested: epic_FileLoader (...) :bad any_cast
...
runtime_error: dd4hep: apply-plugin: Failed to locate plugin epic_FileLoader.
dd4hep: while parsing file:/opt/software/.../epic-26.12.0-.../share/epic/epic.xml
```

`DETECTOR_PATH`, `DETECTOR_CONFIG` and `DETECTOR_VERSION` all look correct, which makes this hard to diagnose. Only `LD_LIBRARY_PATH` is wrong: it does not contain `/opt/software/.../epic-<version>-<hash>/lib`, where `libepic.so` and `libepic.components` live.

### Reproduce

```bash
./eic-shell --version 26.12.0-stable -- 'echo "$DETECTOR_VERSION"; echo "$LD_LIBRARY_PATH"'
# 26.12.0
# /.singularity.d/libs:<prefix>/local/lib:/opt/local/lib      <- no .../epic-26.12.0-.../lib

./eic-shell --version 26.12.0-stable -- \
  'npsim --compactFile $DETECTOR_PATH/$DETECTOR_CONFIG.xml -G -N 1 --outputFile t.edm4hep.root'
# fails with "Failed to locate plugin epic_FileLoader"
```

An interactive session shows the same thing: `echo $LD_LIBRARY_PATH | ./eic-shell` prints no epic library folder.

### Root cause

`/etc/eic-env.sh` is sourced twice, and its profile scripts do not behave correctly on the second pass.

1. **First pass:** when apptainer starts the container, it runs `/.singularity.d/env/99-zz_jug_env.sh`, which does `. /etc/eic-env.sh`. The profile scripts then run in order:
   - `a00_cleanup.sh` resets `LD_LIBRARY_PATH`.
   - `z10`, `z11` and `z14` build `LD_LIBRARY_PATH` back up.
   - `z21_epic_main.sh` sees that `DETECTOR_PATH` is unset and sources `/opt/detector/epic-<version>/bin/thisepic.sh`. That sets `DETECTOR_*` **and** prepends the epic `lib/` folder to `LD_LIBRARY_PATH`. At this point the environment is correct.
2. **Second pass:** both `eic-shell -- <cmd>` (`bash -c '. /etc/eic-env.sh && ...'` in the launcher that `install.sh` generates) and the interactive entry point (`/opt/local/bin/eic-shell`) source `/etc/eic-env.sh` again.
   - `a00_cleanup.sh` resets `LD_LIBRARY_PATH` again, which removes the epic `lib/` folder.
   - `z21_epic_main.sh` now skips `thisepic.sh`, because `DETECTOR_PATH` is already set from the first pass.
   - Result: `DETECTOR_*` survive, but the libraries they need are gone.

The trace was checked inside the container with `env -u DETECTOR_PATH -u DETECTOR_CONFIG bash -x -c '. /etc/eic-env.sh'`. With `DETECTOR_*` unset, `thisepic.sh` runs and `LD_LIBRARY_PATH` comes out correct.

### Scope

- **Verified at run time:** `26.12.0-stable`, `26.09.0-stable` and `nightly` (where `DETECTOR_VERSION=...=main`).
- **Same scripts on disk** (`99-zz_jug_env.sh`, the `LD_LIBRARY_PATH` reset in `a00_cleanup.sh`, `z21_epic_main.sh`, and the second sourcing by the entry point): every stable tag checked from `26.06.0` to `26.12.0`.
- **Not checked:** Docker (macOS) and images from before 26.06.
- **Seen in the wild (2026-12-18):** a fresh Claude Code session with no epic-helper hit this through `./eic-shell -- 'npsim ...'` on `nightly`. It concluded that the nightly geometry was broken and sourced `/opt/detector/epic-26.12.0/bin/thisepic.sh`, which brought the libraries back but mixed the nightly software with the 26.12.0 geometry (see `reference/eic-skills.md`). The same nightly geometry runs under plain `apptainer exec`.
- **Users who follow the tutorials** run `source /opt/detector/epic-main/bin/thisepic.sh` by hand, which restores the libraries. That probably hides the bug, but it also gives them **epic-main** geometry instead of the release that matches their image.

### Workaround

After the environment is set up, re-source the `thisepic.sh` that the first pass chose, keeping its config:

```bash
. "$DETECTOR_PATH/../../bin/thisepic.sh" "$DETECTOR_CONFIG"
```

`epic-helper` does this automatically in `scripts/epic-run exec` and `scripts/epic-run shell` (see `DETECTOR_PRELUDE` there). `scripts/epic-run smoke` fails if the epic `lib/` folder is not on `LD_LIBRARY_PATH`.

### Suggested upstream fixes (any one is enough)

1. **Make `z21_epic_main.sh` re-source on the second pass.** It would source `thisepic.sh` (passing the current `DETECTOR_CONFIG`) when `DETECTOR_PATH` is unset, **or** when that geometry's `lib/` folder is missing from `LD_LIBRARY_PATH`.
2. **Make `a00_cleanup.sh` consistent.** If it resets `LD_LIBRARY_PATH`, it should also unset the `DETECTOR_*` variables that `z21_epic_main.sh` set, so the next pass recomputes both. A `DETECTOR_CONFIG` the user chose deliberately would need to be preserved.
3. **Don't source `/etc/eic-env.sh` twice** in the eic-shell launcher and `/opt/local/bin/eic-shell` when apptainer's `99-zz_jug_env.sh` has already done it. For example, the first pass could set a guard variable.

## 2. Broken pages on eic.github.io

- **Status:** open and not reported.
- **Found:** 2026-12-17, while digesting the site's pages.
- **Symptom:** these return 404:
  - `https://eic.github.io/documentation/`, the folder of the tutorials and FAQ pages, which themselves load;
  - `https://eic.github.io/resources/production_file.html` ("Production Files Access"), which the FAQ links to twice.
- **Impact:** small. A user who follows the FAQ link, or trims a tutorial URL, lands on an error page.
- **Workaround:** none needed. `reference/file-access.md` covers file access.

## 3. The FAQ's decay recipe uses `--macroFile`, which silently ignores it

- **Status:** open and not reported. Page: https://eic.github.io/documentation/faq.html, "How do I disable a particle decay during detector simulation?"
- **Found and verified:** 2026-12-17, `eic_xl:26.12.0-stable`.
- **Symptom:** the FAQ writes a ddsim steering file that sets `SIM.ui.commandsConfigure` (for example, lambda branching ratios), then says to pass it with `--macroFile`. npsim then exits 0 and never runs the commands, so the decay is not changed and nothing warns the user.
- **Reproduce:** with the FAQ's file saved as `nodecay.py`:
  ```bash
  npsim --compactFile $DETECTOR_PATH/$DETECTOR_CONFIG.xml -N 1 -G --gun.particle lambda \
    --gun.momentumMin 5*GeV --gun.momentumMax 5*GeV --gun.thetaMin 80*deg --gun.thetaMax 100*deg \
    --gun.distribution 'cos(theta)' --macroFile nodecay.py --outputFile mac.edm4hep.root
  # exit 0; no "G4DecayTable" in the log
  ```
  The same command with `--steeringFile nodecay.py` prints the table changing from BR 0.639 / 0.358 to 0 / 1.
- **Fix:** the FAQ should say `--steeringFile`.
- **Same page:** the ROOT-macro version of "generated cross-section" declares `TTreeReader tree_reader` and then calls `tree->Scan`, so it does not compile. The command-line version works.

## 4. `Herwig` in the image cannot find `libThePEG.so.30`

- **Status:** open and not reported. The suggested target repository is eic/containers (the spack environment).
- **Found and verified:** 2026-12-17, `eic_xl:26.12.0-stable`. Other tags not checked.
- **Symptom:** `Herwig --version` (and any Herwig command) fails with `error while loading shared libraries: libThePEG.so.30: cannot open shared object file`.
- **Cause:** ThePEG installs its library in `thepeg-2.3.0-*/lib/ThePEG/`. Herwig's RPATH lists `thepeg-2.3.0-*/lib` but not `lib/ThePEG`, and `LD_LIBRARY_PATH` does not contain it either.
- **Workaround:**
  ```bash
  LD_LIBRARY_PATH=$(ls -d /opt/software/linux-x86_64_v2/thepeg-*)/lib/ThePEG:$LD_LIBRARY_PATH Herwig --help
  ```
  This prints Herwig's usage. A full Herwig run was not tried.
- **Fix:** add `lib/ThePEG` to Herwig's RPATH in the spack recipe, or to the environment.

## 5. `abconv` validation plots need more than 2.6 GB

- **Status:** open and not reported. The suggested target repository is eic/afterburner.
- **Found and verified:** 2026-12-17, `abconv` 0.1.3 (package afterburner 0.2.1) in `eic_xl:26.12.0-stable`.
- **Symptom:** `abconv dis.hepmc -o out -f hepmc3`, on 20 Pythia8 events, reached a 2.6 GB resident size and then ended with `std::bad_alloc` under a 3 GB limit. It wrote an empty `out.hepmc`. Under a 2 GB systemd scope, the whole scope was killed with no message. The same command with `--plot-off` finishes in seconds.
- **Likely cause:** the validation histograms, which are on by default, allocate a large fixed amount whatever the number of events. This was not traced in the code.
- **Workaround:** always pass `--plot-off`. epic-helper's reference says so.
- **Related:** the README says the default output format is `hepmc3`, but `abconv -h` in the image says `treeroot`. Pass `-f hepmc3` explicitly.

## 6. `abconv` in the image has no `--seed` and repeats one random sequence

- **Status:** open and not reported. The fix may already exist upstream: the afterburner README documents `--seed`, defaulting to `std::random_device`. The image would then only need a newer afterburner (eic/containers).
- **Found and verified:** 2026-12-17, `abconv` reporting version 0.1.3, from the spack package `afterburner-0.2.1` in `eic_xl:26.12.0-stable`.
- **Symptom:**
  - `abconv --seed 1 ...` fails with "The following argument was not expected: --seed" (exit 109).
  - Two runs on the same input give byte-identical output.
  - Two different Pythia 8 samples (seeds 42 and 43) get the same beam effects event by event. Event 1's vertex is (-0.0571, -0.0038, 9.2401) mm in both files, and event 2's is (-0.0541, 0.0003, 8.1888) mm.
- **Impact:** each file alone is fine. Files merged for more statistics share one sequence of vertices and beam kicks, so beam-effect smearing is not independent between them. Whether the central campaigns are affected depends on the afterburner version they ran; not checked.
- **Workaround:** epic-helper's `simulate --generate` does not use `abconv`: it runs `runBeamShapeHepMC` (eicSimuBeamEffects, also in the image), whose beam effects follow the Pythia seed. For files from other generators, the guide (section 4d) says not to merge several abconv'd files.

## 7. Far-forward off-momentum reconstruction works only for 130 GeV protons

- **Status:** open and not reported. It may be a known gap rather than a bug; the maintainer decides.
- **Found:** 2026-12-18, on Pythia 8 DIS 10x100 runs (`simulate --generate`) and earlier on campaign 10x100 DIS, EICrecon 1.44.0 in `eic_xl:26.12.0-stable`.
- **Symptom:** every event logs `[FOFFMTRK:ForwardOffMRecParticles] [error] No matrix found with matching beam momentum`, and the output omits `ForwardOffMRecParticles`, `ForwardOffMRecLabFrameParticles`, `ReconstructedChargedLambdas` and `ReconstructedTruthSeededChargedLambdas`. Exit code 0; central and electron-side reconstruction are unaffected.
- **Cause:** `src/detectors/FOFFMTRK/FOFFMTRK.cc` (v1.44.0) registers one `MatrixTransferStatic` config, `nomMomentum = 130.0`. `MatrixTransferStatic.cc` takes the beam proton's pz from `MCParticles` (generator status 4) and accepts a matrix within 5 %. The Roman pots (`RPOTS.cc`) have matrices for 41, 100, 130 and 275 GeV.
- **Reproduce:** `epic-run simulate t --generate pythia8-dis --beams 10x100 --events 3 --reconstruct`, then `grep -c "No matrix found" study/t/runs/*/reconstruct.log`.
- **Workaround:** none in epic-helper. The skill tells users the off-momentum and Lambda collections are missing at proton energies other than 130 GeV.

## 8. Without cvmfs, the installer's prebuilt-image download always fails

- **Status:** open and not reported. The suggested target repository is eic/eic-shell, which serves both `install.sh` (get.epic-eic.org) and the `install.py` it downloads (https://eic.github.io/eic-shell/install.py).
- **Found:** 2026-12-18, on a Linux host with apptainer 1.6.0 and no cvmfs, during `epic-run init --allow-download` for `eic_xl:26.12.0-stable`.
- **Symptom:** the install log shows `WARNING: failed to retrieve container artifact`, then `Attempting alternative download from docker registry`. The fallback, `singularity pull docker://eicweb/eic_xl:26.12.0-stable`, works, but it downloads 48 layers (5.14 GB) and builds the SIF on the user's machine. That took 28 min 45 s in total (about 22 min of `mksquashfs`), used up to 24 GB of `/tmp`, and left 9.9 GB in `~/.apptainer/cache`. The user gets no warning that the cheaper path failed.
- **Cause:** without cvmfs, `install.sh` runs `install.py`, which first downloads a prebuilt SIF from `https://eicweb.phy.anl.gov/api/v4/projects/290/jobs/artifacts/<ref>/raw/build/<img>.sif?job=<img>:singularity:default`. Project 290 still exists, but it is the old `containers/eic_container` GitLab project. The artifact URL returns HTTP 404 for every ref checked on 2026-12-18: `v26.12.0-stable`, `v26.09.0-stable`, `v25.08.0-stable`, and `master` with the nightly job. The images are now built from github.com/eic/containers.
- **Reproduce:**
  ```bash
  curl -sI "https://eicweb.phy.anl.gov/api/v4/projects/290/jobs/artifacts/v26.12.0-stable/raw/build/eic_xl.sif?job=eic_xl:singularity:default" | head -1
  # HTTP/1.1 404 Not Found
  ```
- **Impact:** every host without cvmfs pays the slow local build, and the step that fails is silent. Hosts with a small `/tmp` or a home quota can fail late, after the download.
- **Workaround in epic-helper:** `doctor` checks free space in the apptainer temp folder and cache before init, the init gate states the measured cost (5 GB download, 30 minutes, 25 GB temporary space), and the installer's output goes to `install.log` so the user can follow it.
- **Suggested fix:** point `install.py` at a location that serves current SIF images, or drop the artifact step and go straight to the Docker pull, printing its cost before starting.

