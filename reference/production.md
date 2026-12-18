# ePIC simulation production (epic-prod pages): digest

- **Source:** https://eic.github.io/epic-prod/ (pages `documentation/faq.html`, `documentation/input_preprocessing.html`, `documentation/default_datasets.html`, `campaigns/campaigns_reco.html`, `campaigns/campaigns_full.html`, `about/contact.html`). The site was last modified 2026-12-17 (HTTP `Last-Modified`).
- **Read:** 2026-12-18
- **Checked against:** the JLab xrootd listing and Rucio (`file-access.md`), 2026-12-17.

## What is current and what is stale

- **Current:** the input requirements, the naming scheme, the dataset request table, the contact route.
- **Stale:** the FAQ's file example uses campaign `23.06.1` and `epic_brycecanyon`. The access pattern (`xrdfs`, `TFile::Open`, `xrdcp` on `root://dtn2304.jlab.org:8443//jlab-osdf-ro/eic/EPIC/volatile/...`) still works; take campaign and config names from `file-access.md` instead (`epic_craterlake`, 26.07.4 or newer).
- **Incomplete:** the reconstructed-outputs list runs from 24.12.0 to 26.07.4 plus `main`; the Geant4-outputs list has nine of those. Neither lists `26.12.0`, which exists on xrootd with only `epic_craterlake/EW_BSM` (`file-access.md`).

## Getting your own generator files into a campaign (`input_preprocessing.html`)

- **Format:** `hepmc3.tree.root`, converted with https://github.com/eic/hepmc3ascii2root.
- **Tracking:** generator source, scripts, steering files and metadata live in a repository under github.com/eic, github.com/JeffersonLab or github.com/BNLNPPS, with a README that documents every step, including pre- and post-processing (eic-smear, afterburner).
- **File name:** `<generator release tag>_<physics processes>_<e>x<p>_q2_<min>to<max>_run<index>.hepmc3.tree.root`.
- **Release tag:** `Major.Minor.Patch` if you control the generator code (Major invalidates earlier files, Minor makes them less ideal, Patch changes nothing statistically). If you only control steering, `<generator version>-<Major.Minor>`, for example `pythia6.428-1.0`.
- **Directory:** `<processes>/<release tag>/<e>x<p>/q2_<min>to<max>/<file>`, with subprocesses in their own subfolder, for example `DIS/NC/pythia6.428-1.0/10x100/q2_10to100/pythia6.428-1.0_DIS-NC_10x100_q2_10to100_run001.hepmc3.tree.root`.

epic-helper's `generate` stage writes HepMC3 ascii with its steering next to it; that is fine for a study, but a campaign request needs the tracked repository and the converted file above.

## The dataset request table (`default_datasets.html`)

- Simulation requests by the DSCs and PWGs, completed and pending, 405 rows as read. Columns: index, DSC or PWG, dataset path (all under `/volatile/eic/EPIC/EVGEN/`), generator/dataset version (a release URL), number of events, background, new request, pre-TDR use, early-science use, other use, description, priority.
- By group: tracking 265, inclusive 64, EDT 51, semi-inclusive 13, jets/HF 12. By process folder: SINGLE 250, DIS 67, EXCLUSIVE 47, SIDIS 25, BACKGROUNDS 15, DDIS 1. 56 rows are marked for early science, 19 as new requests.
- Use it to find whether a sample exists before generating one: the `EVGEN` path maps to the `RECO/<campaign>/epic_craterlake/...` path of its reconstructed output.

## Asking for help or a new dataset

- The contact page sends users to the ePIC Mattermost **Helpdesk** channel (Production working group). Personal addresses on that page are not recorded here.
