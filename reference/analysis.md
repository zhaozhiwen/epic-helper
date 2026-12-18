# Analysis of ePIC output: digest

- **Sources:**
  - https://eic.github.io/tutorial-analysis/: episodes 01 and 03 dated 2026-12-01; 02, 04 and 05 dated 2026-07-10.
  - https://eic.github.io/tutorial-understanding-sim-output: dated 2026-07 to 2026-09.
- **Read:** 2026-12-16
- **Checked against:** `eic_xl:26.12.0-stable`

## Tools in the image

- **verified (run):** ROOT 6.40.04 with PyROOT, uproot 5.7.1, awkward 2.9.0, numpy, matplotlib 3.10.9, and the XRootD Python bindings. The tutorial asks for ROOT 6.30 or newer, which this satisfies.
- **verified (run):** no `pip install` is needed inside the container. The tutorial's Colab `pip install` steps are only for working outside eic-shell.

## Verified uproot pattern (2026-12-16)

```python
import uproot, awkward as ak, numpy as np
t = uproot.open("pi_5GeV_barrel.eicrecon.edm4eic.root")["events"]
mc = t.arrays(["MCParticles.PDG", "MCParticles.generatorStatus",
               "MCParticles.momentum.x", "MCParticles.momentum.y", "MCParticles.momentum.z"])
gen = mc[mc["MCParticles.generatorStatus"] == 1]          # thrown particles
r = t.arrays(["ReconstructedChargedParticles.momentum.x",
              "ReconstructedChargedParticles.momentum.y",
              "ReconstructedChargedParticles.momentum.z"])
```

- **verified (run):** for one 5 GeV pi+ in the barrel, the generated PDG was `[211]` and the reconstructed |p| was 5.043 GeV.
- **verified (run):** branch names use the form `<Collection>.<field>`. Fields of a vector type are written as `momentum.x`.
- **unverified (tutorial):** truth matching goes through `_ReconstructedChargedParticleLinks_from.index` and `_ReconstructedChargedParticleLinks_to.index`. Older files used `...Associations`; this file has `ReconstructedChargedParticleLinks` and `...Associations`.

## Inclusive kinematics (verified on 10 NC DIS 10x100 events)

```python
a = t.arrays(["InclusiveKinematicsTruthBare.x", "InclusiveKinematicsTruthBare.Q2",
              "InclusiveKinematicsElectron.x", "InclusiveKinematicsElectron.Q2"])
q2_true = ak.firsts(a["InclusiveKinematicsTruthBare.Q2"])   # one entry per event
```

- **verified (run):** electron-method Q² tracks truth well, for example 7.47 against 7.46 and 2.15 against 2.12. Electron-method x is poor at high x (low y); one event even gave x = -0.004. That is the electron method's known weakness, so use the DA or Sigma methods (`InclusiveKinematicsDA`, `...Sigma`, `...ESigma`) or the ML method for x at low y.
- **verified (run), outliers:** in 10 DIS events, one had electron-method Q² = 0.09 against a truth of 1.86, probably because the wrong electron was picked. With samples this small, quote the median and an outlier count rather than mean and std; `epic-run analyze` does this. Without that event, the median relative bias is +0.6% and the std 4%.
- **verified (run):** the truth collection is `InclusiveKinematicsTruthBare`. `InclusiveKinematicsTruth_objIdx` is an index branch, not data.

## Collections in the 26.12.0 image's EICrecon (1.44.0) output (verified: 449 collections in a gun file, 441 in a DIS file)

- **verified (run), trap:** some collections are podio subset collections, stored only as `<name>_objIdx`. Examples are `InclusiveKinematicsTruth`, `ScatteredElectronsEMinusPz`, `ScatteredElectronsTruth` and `CentralTrackerMeasurements`. uproot can't read their fields directly. Use the podio reader, or the full collections (`InclusiveKinematicsTruthBare`, `ReconstructedParticles`). See `data-model.md`.

- **Inclusive kinematics:** `InclusiveKinematicsElectron`, `InclusiveKinematicsDA`, `InclusiveKinematicsJB`, `InclusiveKinematicsSigma`, `InclusiveKinematicsESigma`, `InclusiveKinematicsML` and `InclusiveKinematicsTruthBare`.
- **Particles:** `ReconstructedParticles`, `ReconstructedChargedParticles`, `ReconstructedChargedRealPIDParticles`, `ReconstructedNeutralParticles` and `ReconstructedTruthSeededChargedParticles`.
- **Jets:** `ReconstructedJets`, `ReconstructedChargedJets`, `ReconstructedNeutralJets` and `ReconstructedCentauroJets`.
- **Others:** `ReconstructedBreitFrameParticles` and `ReconstructedLambdaCandidates`.

## ROOT

- **unverified (tutorial):** `events->Draw("MCParticles.momentum.z>>h1(100,0,100)")` works interactively. The TTreeReader macro is run as `root -l -q trackAnalysis.C`, and the RDataFrame version as `root -l -q EfficiencyAnalysisRDF.C++`, which needs the EDM4hep and EDM4eic headers that eic-shell provides.
- **Plots in batch mode:** use `root -l -b -q`. PNG output has not been tested; SVG and PDF are the safe choices.

## Not available yet

- **stale/missing:** the analysis tutorial says a PODIO-reader example will be "provided in the near future" (as of March 2026).
