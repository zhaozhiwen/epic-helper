# Campaign file access (Rucio, XRootD): digest

- **Source:** https://eic.github.io/tutorial-file-access. Episode 02 is dated 2026-11-24; episodes 01 and 03 are dated 2026-07-10.
- **Also:** https://eic.github.io/tutorial-analysis/ (landing page and episode 01)
- **Read:** 2026-12-16
- **Checked against:** `eic_xl:26.12.0-stable` through `epic-run exec`

## Access model

- **verified (run):** `rucio whoami` works inside the container without any setup. It reports `account : eicread` with `account_type : GROUP`, a shared read-only group account, and needs no personal credentials.
- **verified (run):** anonymous XRootD listing works on JLab: `xrdfs root://dtn2304.jlab.org:8443 ls /jlab-osdf-ro/eic/EPIC/cache/RECO`.
- **Recommended workflow (from the tutorial):** find files with Rucio, then stream or download them with XRootD. The S3 server is deprecated.
- **Tutorial warning:** campaigns older than about 6 months may not be directly accessible. **Verified (run):** the JLab cache still lists RECO campaigns from 22.10.0 through 26.07.4, plus `main`.
- **Verified (run, 2026-12-17):** a `26.12.0` RECO campaign has started. So far it holds only `epic_craterlake/EW_BSM` (Rucio: `epic:/RECO/26.12.0/epic_craterlake/EW_BSM/LFV/pythia8.307-1.0/etau/18x275/q2_100to2500`). The `volatile` and `cache` trees list the same 61 campaign folders (exit 0, identical listings).

## Campaign tags are not software tags

- **verified (run):**
  - The newest full RECO campaign is **26.07.4**, while the software image is 26.12.0. A 26.12.0 campaign started on 2026-12-17 with EW_BSM samples only (see above).
  - Campaign `YY.MM.V` is the software release it was produced with.
  - To compare your own simulation with campaign files, use the same tag (`epic-run init --tag 26.07.4-stable` in a separate workspace) or accept the mismatch.

## Rucio

- **verified (run):** `rucio did list --short "epic:/RECO/26.*"` lists datasets, for example `epic:/RECO/26.07.3/epic_craterlake/DIS/BeAGLE1.03.02-5.0/eAg/9x115/q2_10to100`.
- **verified (run):** `xrdfs root://dtn2304.jlab.org:8443 ls /jlab-osdf-ro/eic/EPIC/cache/EVGEN` lists `BACKGROUNDS`, `CI`, `DDIS`, `DIS`, `Djangoh` and more. These are the HepMC3 inputs.
- **unverified (tutorial):**
  - `rucio did content list --short <did>` lists the files in a dataset.
  - `rucio download <did>` downloads into the current folder.
- **verified (run):**
  - `rucio did list --short "epic:/EVGEN/DIS/NC/10x100*"` lists `epic:/EVGEN/DIS/NC/10x100/minQ2=1`, `=10`, `=100` and `=1000`.
  - `rucio replica list file --protocols root --pfns --rses isopenaccess "epic:/EVGEN/DIS/NC/10x100/minQ2=1"` gives `root://dtn2304.jlab.org:8443//jlab-osdf-ro/eic/EPIC/cache//EVGEN/DIS/NC/10x100/minQ2=1/pythia8NCDIS_..._hiDiv_<n>.hepmc3.tree.root`. Each file is about 1.35 GB and dates from 2023. npsim streams these URLs directly; see `simulation-npsim.md`.
- **unverified (tutorial):** metadata filters (March 2026 and later):
  - `rucio did list --short --filter 'software_release=26.*, electron_beam_energy_gev==10, ion_beam_energy_gev==130, ion_species==p, data_level==reconstruction' 'epic:*'`
  - Other keys: `requester_pwg`, `generator`, `is_background_mixed`, `gun_particle`, `q2_min_gev2`, `q2_max_gev2`.
  - **verified (run):** on 2026-12-16, both `--filter 'software_release=26.1*'` and `epic:/RECO/26.1*` returned 0 datasets, with exit code 0 (no timeout). On 2026-12-17, `epic:/RECO/26.12*` listed one EW_BSM dataset.
- **DID naming:** `epic:/<LEVEL>/<release>/<geometry>/<class>/<process or generator>/<beams AxB>/<cuts>`. `<LEVEL>` is `EVGEN`, `FULL` or `RECO`.

## XRootD paths

- **verified (run):**
  - JLab: `root://dtn2304.jlab.org:8443//jlab-osdf-ro/eic/EPIC/cache/RECO/<release>/...`
  - Example: `.../RECO/26.03.0/epic_craterlake/DIS/NC/18x275/minQ2=10/pythia8NCDIS_18x275_minQ2=10_beamEffects_xAngle=-0.025_hiDiv_1.0000.eicrecon.edm4eic.root` exists.
- **unverified:**
  - BNL: `root://epicxrd1.sdcc.bnl.gov:1095//eic/EPIC/RECO/...`. The path is the Rucio DID name with `epic:` replaced by `/eic/EPIC`.
  - Download one file: `xrdcp <root-url> ./`. A RECO file is typically 50 to 80 MB. **Ask before bulk downloads.**
  - Stream without downloading: `uproot.open("root://...")["events"]` works, and so does ROOT's `TFile::Open("root://...")`.

## eic-mcp

- **on disk:** `eic-mcp` and `rucio-eic-mcp` are in `/opt/local/bin`. They are optional MCP servers covering uproot, xrootd and rucio (see https://eic.github.io/tutorial-mcp/). The plugin does not depend on them.
