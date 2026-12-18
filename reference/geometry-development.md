# Geometry development with DD4hep: digest

- **Sources:**
  - https://eic.github.io/tutorial-geometry-development-using-dd4hep/ (episode 01 dated 2026-11-05; episodes 02 and 03 dated 2026-10-06)
  - https://github.com/eic/epic (README)
  - https://eic.github.io/tutorial-modifying-geometry-digitization-etc (a "Beta" pilot with no dates; see the stale items below)
- **Read:** 2026-12-17
- **Checked against:** `eic_xl:26.12.0-stable` through `epic-run exec`
- **Local build:** run on 2026-12-17 from tag 26.12.0 (commit 15737ff, 2026-11-29), inside the container under a 3 GB cap with `-j2`.
- **Through the plugin (2026-12-18):** `epic-run dev get epic`, `dev build epic`, `dev overlaps|display --config C` and `simulate --dev epic` wrap these steps; `tests/geo-chain-test.sh` runs them end to end, including a vertex barrel layer-0 move from 38 to 40 mm that moves the minimum hit radius from 38.04 to 40.04 mm (pi+ at 5 GeV, |eta| < 0.2, `epic_vertex_only`).

## Where the geometry lives in the image

- **verified (on disk):** `/opt/detector/` holds `epic-26.08.0` to `epic-26.12.0` and `epic-main`. The default is the release that matches the image tag.
- **verified (on disk):** each geometry's `bin/` has only `thisepic.sh` and `g4MaterialScan_to_csv`. The overlap script `scripts/checkOverlaps.py` is **not** in the image; it is in the epic repository.
- **verified (run):** `source /opt/detector/epic-26.11.0/bin/thisepic.sh epic_craterlake` switches to that geometry: `DETECTOR_VERSION=26.11.0`, `DETECTOR_CONFIG=epic_craterlake`.

## How a geometry is described

- **XML compact files** (`compact/`) hold the parameters: dimensions, materials and positions. `epic.xml` includes one file per subsystem through `<include ref="${DETECTOR_PATH}/compact/..."/>` (tutorial ep. 1).
- **C++ detector plugins** (`src/`): the `type` attribute of `<detector>` names one. For example, `epic_VertexBarrel` maps to `src/BarrelTrackerWithFrame_geo.cpp`, via `DECLARE_DETELEMENT(epic_VertexBarrel, create_BarrelTrackerWithFrame)` (ep. 1).
  - A well-written plugin covers many configurations without code changes.
- **Composite configs** (`epic_craterlake*.xml`) are generated at build time from YAML files in `configurations/` (from the modifying-geometry pilot; not checked).
- **verified (on disk):** `epic_vertex_only.xml` exists in the image. It is the small config the tutorial uses for fast iteration.

## Build and use a local geometry

```bash
git clone https://github.com/eic/epic && cd epic
git checkout 26.12.0                     # match your image; the tutorial's 25.08.0 is only for its exercise
cmake -B build -S . -DCMAKE_INSTALL_PREFIX=install
cmake --build build -j4
cmake --install build                    # README; the tutorial folds this into `cmake --build build -- install`
source install/bin/thisepic.sh epic_craterlake
```

- **verified (run):**
  - **Build costs:** configure took 14 s, `cmake --build build -j2` 1 min 49 s, and install under 1 s. The whole job peaked at 0.83 GB.
  - **Install contents:** `install/` holds `bin/thisepic.sh` and the same 78 XML configs as the image.
- **verified (run):** after `source install/bin/thisepic.sh epic_vertex_only`, `DETECTOR_PATH` points to `install/share/epic` and `DETECTOR_VERSION=26.12.0`.
  - `DETECTOR_CACHE` still points at the image's copy.
- **verified (run):** npsim with the local `epic_vertex_only.xml` ran 10 pi+ in 5.1 s at 0.84 GB peak, with `VertexBarrelHits` in the output. A single-subsystem config is far cheaper than the full detector (about 1 min and 2.4 GB).
- **verified (run, 2026-12-17):** the full chain on a local `epic_craterlake` build. After `. install/bin/thisepic.sh epic_craterlake`, `DETECTOR_PATH` points to `install/share/epic` and the local `lib/` is on `LD_LIBRARY_PATH`. npsim (2 pi+, 62 s, 2.4 GB) and then eicrecon in the same environment (28 s, 2.6 GB) both exit 0. eicrecon's log shows `loading geometry file: '<epic-src>/install/share/epic/epic_craterlake.xml'`, so reconstruction follows `DETECTOR_PATH` with no extra option.
- Edit the files in `compact/` and rebuild. Edits made directly in `install/share/epic` work without recompiling, but the next build overwrites them (ep. 3).
- **Expected cost:** the pilot tutorial quotes "15+ minutes" for epic or EICrecon on a Silicon Mac. epic measured 2 minutes here (above), and EICrecon about 11 minutes (`reconstruction-eicrecon.md`).

## Viewing and checking

- **verified (run):** `dd_web_display -o vertex_geometry.root --export $DETECTOR_PATH/epic_vertex_only.xml` took 1.8 s, used 0.33 GB of memory, and wrote a 116 KB TGeo file.
  - Open the file in a ROOT/JSROOT viewer (https://root.cern/js/latest) or in ROOT.
  - Without `-o`, the file is `detector_geometry.root`.
- **verified (run):** overlap check, `python3 scripts/checkOverlaps.py -c $DETECTOR_PATH/epic_vertex_only.xml`, run against the epic source tree. It took 26 s and ended with "Geometry overlaps check completed !" and exit 0. Look in its log for reported overlaps. CI runs the same check on every pull request (ep. 3).
- **unverified (the tutorial warns it may not work):** Geant4 Qt display, `npsim --runType qt --compactFile ...`. It needs X11 forwarding.
- **verified (run), gotcha:** npsim with `--gun.thetaMin/Max` but no `--gun.distribution` stops with `FATAL Unknown distribution density: None`. Pass `--gun.distribution uniform` (or `cos(theta)`).

## Contributing

- Commit on a branch and open a pull request against `main` on github.com/eic/epic (ep. 3). Coding guidelines: https://github.com/eic/EICrecon/blob/main/CONTRIBUTING.md, which epic's README links to.
- **CI:** the `linux-eic-shell` workflow builds the change, and an overlap check runs on the pull request.
- Geometry releases are tagged monthly (ep. 1). An image picks up a geometry tag when eic/containers pins it; see `docs/epic-software-guide.md`.

## Stale

- **stale:** the modifying-geometry pilot runs `source /opt/detector/epic-nightly/setup.sh`. Neither `epic-nightly` nor `setup.sh` exists in 26.12.0: the geometries are `epic-<version>` and `epic-main`, and the script is `bin/thisepic.sh`.
  - The geometry tutorial ep. 1 also mentions a `setup.sh` in the install directory. Use `install/bin/thisepic.sh`.
- **stale:** the same pilot builds through `drich-dev`'s `build.sh`, with a hard-coded personal install prefix, and clones over SSH (`git@github.com:`). Use the plain cmake steps above instead.
- **careful:** tutorials that run `source /opt/detector/epic-main/bin/thisepic.sh` load the development geometry, not the release in your image.
