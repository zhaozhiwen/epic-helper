# Computing resources, beam conditions and software principles: digest

- **Sources** (none shows a date):
  - https://eic.github.io/resources/overview.html (computing resources at BNL and JLab)
  - https://eic.github.io/resources/simulations.html (note on accelerator and beam conditions)
  - https://eic.github.io/activities/principles.html (statement of software principles)
- **Read:** 2026-12-17
- **Checked against:** nothing to run. These pages have no commands for the image. Numbers below are as the pages state them and may be out of date.

## Computing resources (BNL and JLab)

- **Accounts:** use an existing BNL or JLab account, or request one.
  - BNL: the page links a request form (a Google document).
  - JLab: https://misportal.jlab.org/jlabAccess/, registering as `User-remote` with `EIC` as the sponsor.
- **CPU:**
  - BNL: 384 dedicated EIC batch slots (6 nodes of 64 cores, dual AMD EPYC 7351) plus one interactive node, 1,000 allocated slots, and opportunistic access to about 31k shared slots.
  - JLab: EIC is one of ten projects sharing a 10% fair share of a 25k-slot cluster: about 7.6 M core-hours a year if the others are idle, 0.8 M if all are busy.
- **Batch:** both labs accept OSG jobs. At BNL they are opportunistic; at JLab they count against the EIC quota.
- **Storage (snapshot):**
  - BNL: `/eic/data` (6 TB) and `/gpfs02/eic/DATA` (400 TB), plus a planned 1 PB S3 or XRootD pool.
  - JLab: 5 TB volatile and 5 TB cache with automatic deletion; XRootD available.
- **Other services:** CernVM-FS (Stratum 0 at BNL, Stratum 1 at JLab), which is what lets this plugin use the image without a download; Globus for transfers at both labs.
- **For this plugin:** nothing here changes how `epic-run` works. It runs on any host with apptainer or Docker; cvmfs avoids pulling and building the image (5 GB download, 30 min; `tutorial-setting-up-environment.md`). Campaign files are read anonymously through XRootD (`file-access.md`), with no lab account.

## Beam conditions note

- **The note:** "Accelerator and Beam Conditions Critical for Physics and Detector Simulations for the Electron-ion Collider", https://github.com/eic/documents/blob/master/reports/general/Note-Simulations-BeamEffects.pdf. A movie of the 18x275 GeV bunch crossing is in the same folder.
- **Effects it covers:** the beam crossing angle, the crab rotation, the beam energy spread, the angular divergence and the vertex spread. The page says they can change both the physics reach and the detector design, so physics and detector simulations should include them.
- **In practice:** campaign EVGEN files already include them (`_beamEffects_xAngle=-0.025_hiDiv_` in the file names). For your own events, `runBeamShapeHepMC` applies them inside Pythia 8, and the afterburner (`abconv`) to any generator's output, without the √s spread. See `event-generators.md` and `beam-effects.md`.
- **Analysis consequence** (Indico tutorial, `analysis-practice.md`): reconstructed output is in the ePIC lab frame, with the electron beam along -z and the proton beam at a -25 mrad crossing angle. Any boost to another frame is the analyzer's job.

## Statement of software principles

The community-endorsed principles for EIC software (PDF linked from the page), in short:
1. A diverse, inclusive workforce.
2. One software stack for online and offline, with streaming readout, autonomous calibration and fast turnaround.
3. Heterogeneous, distributed computing (HTC and HPC, accelerators where useful), with a modular design.
4. User-centered design: low barriers for small groups, modular tools.
5. Open, simple, self-descriptive, flat data formats.
6. Reproducible analyses, with data and analysis preservation in the workflow.
7. Open source with attribution, core-group maintenance, training and support.
8. A production-ready stack throughout development, measured by metrics.

Principle 6 is the reason epic-helper records every run's full command, tags and inputs in `config.json`, and starts every run fresh.
