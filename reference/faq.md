# ePIC software FAQ: digest

- **Source:** https://eic.github.io/documentation/faq.html (no date on the page; its examples use the January 2025 campaign 25.01.1)
- **Read:** 2026-12-17
- **Checked against:** `eic_xl:26.12.0-stable` through `epic-run exec`
- **Help channels named on the page:** the Mattermost helpdesk (https://chat.epic-eic.org/main/channels/helpdesk) for urgent questions, and the FAQ mailing list for new questions.
- About half of the answers are still marked TODO on the page. Only the useful ones are kept here.

## Campaign files

- **Layout:** `<base>/<campaign>/<detector config>/<physics process>/<generator release, if any>/<e>x<p>/<Q2 range>/`. The campaign list is at https://eic.github.io/epic-prod/campaigns/campaigns_reco.html. The epic-prod site (requirements for your own input files, the request table) is digested in `production.md`.
- **verified (run):** the FAQ's example campaign `25.01.1` still exists (`.../RECO/25.01.1/epic_craterlake/` holds `BACKGROUNDS`, `DIS`, `EXCLUSIVE`, `SIDIS` and `SINGLE`), but its example folder `DIS/NC/18x275/minQ2=1000` listed nothing. On 2026-12-17, `/jlab-osdf-ro/eic/EPIC/volatile/RECO` and `/jlab-osdf-ro/eic/EPIC/cache/RECO` list the same 61 campaigns, from 22.10.0 to 26.12.0 plus `main` and test folders. Use `cache`, as in `file-access.md`.
- **verified (run):** inputs mirror the output tree under `EVGEN`. For example, `xrdfs root://dtn2304.jlab.org:8443 ls /jlab-osdf-ro/eic/EPIC/volatile/EVGEN/DIS/NC/10x100/minQ2=1` lists `pythia8NCDIS_10x100_minQ2=1_beamEffects_xAngle=-0.025_hiDiv_<n>.hepmc3.tree.root`.
- **Covered elsewhere:** opening files with `TFile::Open("root://...")` and copying with `xrdcp` are in `file-access.md`.
- **What changed in a campaign:** read the release notes of the epic and EICrecon tags the campaign used (https://github.com/eic/epic/releases, https://github.com/eic/eicrecon/releases).
- **Broken link:** "Production Files Access" (https://eic.github.io/resources/production_file.html) returns 404; see `docs/BUG.md`.

## Generator cross-section of a dataset

- **verified (run):** the cross-section is stored in the HepMC3 tree attributes. This reads it from the last event of an EVGEN file without downloading the file:
  ```bash
  root -l -b -q 'root://dtn2304.jlab.org:8443//jlab-osdf-ro/eic/EPIC/volatile/EVGEN/DIS/NC/18x275/minQ2=1/pythia8NCDIS_18x275_minQ2=1_beamEffects_xAngle=-0.025_hiDiv_1.hepmc3.tree.root' \
    -e 'hepmc3_tree->Scan("hepmc3_event.attribute_string", "hepmc3_event.attribute_id==0 && hepmc3_event.attribute_name ==\"GenCrossSection\"", "colsize=30", 1, hepmc3_tree->GetEntries()-1)'
  ```
  It printed `7.43109082e+05 4.59555680e+02` at row 999457: the cross-section and its error. HepMC3 stores cross-sections in pb, so this is about 743 nb.
- The suffix `_1` in the file name is the input file that the RECO files ending `_1.<nnnn>.eicrecon...` were made from.
- **broken (FAQ):** the FAQ's ROOT-macro version declares `tree_reader` but then calls `tree->Scan`, so it does not compile. Use the command above.

## Switching off a decay in simulation

- **verified (run):** to change a particle's branching ratios in npsim, put Geant4 UI commands in a **steering file** and pass it with `--steeringFile`:
  ```python
  from DDSim.DD4hepSimulation import DD4hepSimulation
  SIM = DD4hepSimulation()
  SIM.ui.commandsConfigure = [
      "/particle/select lambda",
      "/particle/property/decay/select 0", "/particle/property/decay/br 0",   # p pi-
      "/particle/property/decay/select 1", "/particle/property/decay/br 1",   # n pi0
      "/particle/property/decay/dump",
  ]
  ```
  `npsim ... --steeringFile nodecay.py` printed the lambda decay table changing from BR 0.639 / 0.358 to 0 / 1.
- **broken (FAQ):** the FAQ says to pass this file with `--macroFile`. That option expects a Geant4 macro. npsim then ignores the file **without any error** (exit 0, no table printed), so the decay is not changed. Recorded in `docs/BUG.md`.

## Physics questions it answers

- **Beam effects on a particle gun:** not possible. Beam effects come from the afterburner, which needs HepMC input (see `event-generators.md`).
- **PID (FAQ, unverified):** `ReconstructedParticles.PDG` holds the chosen hypothesis. The `particleIDs` relation holds all hypotheses, for experts. There is no common PID-likelihood recipe yet.
- **Reconstructed to truth:** the FAQ has no answer yet. The association collections are covered in `data-model.md`.
- **(SI)DIS variables by method:** the FAQ says `InclusiveKinematicsDA` may not be computed in campaigns. **verified (run):** a default 26.12 eicrecon run writes `InclusiveKinematicsDA` along with the other methods (see `inclusive-kinematics.md`).
- **Track-cluster matching, starter analysis macros, beam-magnet settings:** no answer yet. Point users to the helpdesk.
