# Setting up the ePIC software environment: digest

- **Source:** https://eic.github.io/tutorial-setting-up-environment/ (episodes 01–03 are dated 2026-07-10)
- **Installer:** https://get.epic-eic.org (its script was read 2026-12-16)
- **Pinned image checked:** `eic_xl:26.12-stable` / `26.12.0-stable` on cvmfs, 2026-12-16. Files were listed on disk first. Then a real install was run (`install.sh -p <scratch> -v 26.12.0-stable`), followed by `epic-run smoke` and `exec`.

## eic-shell installer

- **verified (script read):** the installer defaults are `CONTAINER=eic_xl` and `VERSION=nightly`. A plain `curl ... | bash` therefore gives **nightly**.
- **verified (script read):**
  - Options: `-p PREFIX`, `-v VERSION`, `-c CONTAINER`, `-n` (`--no-cvmfs`), `-t TMPDIR`, and `-d` (force Docker).
  - It writes `PREFIX/eic-shell` and `PREFIX/local/lib/`.
- **verified (run):** if `/cvmfs/singularity.opensciencegrid.org/eicweb/<container>:<version>` exists, the installer only symlinks to it, with no download. With cvmfs, a real install took seconds: it wrote `eic-shell`, plus `local/lib/eic_xl-26.12.0-stable` as a link to cvmfs. Otherwise it downloads the full image, "up to about 13 GB" according to the tutorial. **verified (run, 2026-12-18, a host without cvmfs, `epic-run init --allow-download`):** the prebuilt-image URL that `install.py` tries (`eicweb.phy.anl.gov` job artifact) returned 404 (`../docs/BUG.md` entry 8), so it fell back to `singularity pull docker://eicweb/eic_xl:26.12.0-stable`: 48 layers, 5.14 GB downloaded, about 22 min of `mksquashfs`, 28 min 45 s in total. The temporary build took up to 24 GB in `/tmp`, the apptainer cache kept 9.9 GB (layers plus a cached SIF), and the SIF is 4.5 GB. Then `smoke` passed and a 10-event pi+ simulate and reconstruct ran (125 s and 56 s on that 4-core host).
- **verified (script read):** the generated `eic-shell` accepts `--version <tag>` at run time, but that only re-points the image to a cvmfs path. The Docker launcher does not have this option, so the plugin pins the tag at install time instead.
- **verified (script read):** `eic-shell -- <cmd>` sources `/etc/eic-env.sh` before running the command. A single string is passed to `eval`, so pipes and `;` work; several arguments are run as given.
- **verified (script read):** the installer adds these bind paths when they exist: `/w /work /media /scratch /volatile /cache /cvmfs /gpfs*`, plus the top-level directory of the prefix.
- **verified (script read):** the macOS and arm64 install uses Docker. The plugin does not test that path.

## Image contents (`eic_xl:26.12.0-stable`)

- **on disk:** `/opt/local/bin` contains `npsim`, `ddsim`, `eicrecon`, `dd_web_display`, `eic-info`, `eic-mcp` and `rucio-eic-mcp`.
- **on disk:** `/opt/detector/` holds `epic-26.08.0` through `epic-26.12.0`, plus `epic-main`.
- **on disk:** `/etc/profile.d/z21_epic_main.sh` does nothing if `DETECTOR_PATH` or `DETECTOR_CONFIG` is already set. Otherwise:
  - For a `-stable` image it sources `/opt/detector/epic-<version>/bin/thisepic.sh`, using the version from `/etc/jug_info`.
  - For anything else, nightly included, it sources `epic-main`.
- **on disk:** the shell prompt is still built from `/etc/jug_info` (for example `jug_xl+>` for a stable image), so tutorial text that mentions the `jug_*` prompt is legacy naming but still matches.
- **on disk:** the `/etc/jug_info` version line depends on the tag:
  - `26.12.0-stable` → `jug_dev: 26.12.0-stable-default-<sha>`, so it loads **epic-26.12.0**.
  - `26.12-stable` (floating) → `jug_dev: 26.12-stable-default-<sha>`. That has no patch number, so the version regex does not match and it loads **epic-main**. **Verified (run):** `eic-shell --version 26.12-stable -- 'echo $DETECTOR_VERSION'` prints `main`. **Pin full `YY.MM.P-stable` tags only;** `epic-run install` rejects floating tags.
  - `nightly` → `jug_dev: master-nightly-<sha>`, so it loads epic-main.
- **on disk:** `thisepic.sh` (epic-26.12.0) sets `DETECTOR=epic`, `DETECTOR_PATH=/opt/software/.../epic-26.12.0-<hash>/share/epic`, `DETECTOR_CONFIG=${1:-epic}` (so the default is **`epic`**), and `DETECTOR_VERSION=26.12.0`.
  - `share/epic/` contains 78 XML configs, including `epic.xml`, `epic_craterlake.xml`, and beam-specific variants such as `epic_craterlake_18x275.xml` and `epic_craterlake_10x100.xml`.
- **verified (run), gotcha: the environment is sourced twice.**
  - What happens: apptainer's `/.singularity.d/env/99-zz_jug_env.sh` sources `/etc/eic-env.sh` when the container starts. Then both `eic-shell -- <cmd>` and the interactive entry script `/opt/local/bin/eic-shell` source it **again**. On that second pass, `a00_cleanup.sh` resets `LD_LIBRARY_PATH`, and `z21_epic_main.sh` skips `thisepic.sh` because `DETECTOR_PATH` is already set.
  - Result: the epic plugin libraries are missing, and npsim and eicrecon fail with `Failed to locate plugin epic_FileLoader`.
  - Scope: verified at run time on 26.12.0-stable, 26.09.0-stable and nightly. The tags from 26.06.0 on have the same scripts on disk. A plain interactive `eic-shell` is affected too (verified).
  - `epic-run shell` also re-sources `thisepic.sh`.
  - Fix in this plugin: `epic-run exec` re-sources `$DETECTOR_PATH/../../bin/thisepic.sh $DETECTOR_CONFIG`, and `smoke` checks `LD_LIBRARY_PATH`.
  - Upstream: written up in `docs/BUG.md`, which includes a reproduction and suggested fixes; not reported yet.
- **on disk (gotcha):** apptainer passes the host environment into the container. A `DETECTOR_PATH` or `DETECTOR_CONFIG` already set in the host shell stops the auto-load, and the stale geometry is used silently. `epic-run smoke` catches this by checking that `DETECTOR_VERSION` matches the tag.

## Tutorial items

- **unverified:** episode 02 says the prompt is `jug_dev>` and that `which ddsim` gives `/opt/local/bin/ddsim`. The binary's location is confirmed on disk; the prompt text is not checked.
- **unverified:** `eic-shell --upgrade` matters only without cvmfs. With cvmfs it upgrades just the launcher script, because cvmfs updates the image every 24 hours.
- **unverified:** episode 03 describes the GitHub workflow for EICrecon (clone, build inside the container, `clang-format`, open a pull request). For developer work, see `reconstruction-eicrecon.md`.

## Verified at run time (2026-12-16, `26.12.0-stable`, `epic-run smoke`)

- **verified (run):** `npsim`, `ddsim`, `eicrecon`, `root` and `python3` are all on PATH, and `ddsim --help` succeeds.
- **verified (run):** `DETECTOR_PATH=/opt/software/linux-x86_64_v2/epic-26.12.0-<hash>/share/epic`, `DETECTOR_CONFIG=epic` and `DETECTOR_VERSION=26.12.0`; `epic.xml` is present.
- **verified (run):** `eic-info` prints the Spack environment: Spack 1.2.2, Python 3.13.5, root specs `algorithms`, `edm4eic`, `eicrecon`, `epic@26.08.0` … `epic@26.12.0` and `epic@main`, then the included specs. It suits provenance records.
- **verified (run):** a cold `smoke` takes about 7 s on cvmfs.
