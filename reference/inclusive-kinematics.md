# Inclusive DIS kinematics (x, Q², y): digest

- **Sources:**
  - https://eic.github.io/tutorial-kinematic-reconstruction/ (episodes dated 2026-07-10 to 2026-10-06)
  - https://github.com/eic/python-analysis-bootcamp (4 notebooks, no date shown)
- **Read:** 2026-12-17
- **Checked against:** `eic_xl:26.12.0-stable`, on our own 26.12 reconstruction of 10 NC DIS 10x100 events (`epic_craterlake_10x100`)

## What EICrecon provides

- **verified (run):** `InclusiveKinematics<Method>` collections, each with x, y, Q², W and ν:
  - `Electron`, `JB`, `DA`, `Sigma` and `ESigma`;
  - truth as `InclusiveKinematicsTruthBare`, a full collection that uproot can read;
  - `InclusiveKinematicsTruth`, a podio subset collection (see `data-model.md`).
- **Inputs to those methods** (tutorial):
  - `ScatteredElectronsEMinusPz`: reconstructed particles with a matched track and calorimeter cluster that pass an E/p cut, ordered by momentum. Taking element [0] loses efficiency at high y.
  - `ScatteredElectronsTruth`: the scattered electron picked using truth information.
  - `HadronicFinalState`: `getSigma()` is Σ(E − p_z) and `getPT()` is the transverse momentum of the hadronic final state. EICrecon boosts to correct for the crossing angle.
- **Scope** (tutorial): each `InclusiveKinematics<Method>` is computed for one scenario only, for example perfect electron ID or electron energy from tracking. Your analysis may want other choices.

## Methods

E_e and E_p are the beam energies, (E, θ) the scattered electron, and σ_h and p_T,h the hadronic final state:

- **Electron:** Q² = 2 E_e E (1 + cos θ), y = 1 − (E/E_e) sin²(θ/2), x = Q²/(4 E_e E_p y).
- **JB:** y = σ_h/(2 E_e), Q² = p_T,h²/(1 − y).
- **Double angle:** α_h = σ_h/p_T,h, α_e = tan(θ/2), y = α_h/(α_e + α_h), Q² = 4 E_e²/(α_e (α_h + α_e)).
- **Sigma:** y = σ_h/(σ_h + E (1 − cos θ)), Q² = E² sin²θ/(1 − y).
- **e-Sigma:** Q² from the electron method, x from the Sigma method, y = Q²/(4 E_e E_p x).
- **Choosing a method** (tutorial): the electron method is best at high y; JB and double angle do better at low y. At low Q², calorimeter energies beat tracking for the electron.

## Verified against EICrecon (2026-12-17)

**Electron method, 4-vector form.** Take the beams with the 25 mrad crossing angle:
- electron e_i = (0, 0, −E_e, E_e);
- proton p_i = (−E_p sin 0.025, 0, E_p cos 0.025, E_p);
- scattered electron e' = `ScatteredElectronsEMinusPz[0]`.

Then Q² = −(e_i − e')² and y = p_i·(e_i − e')/(p_i·e_i).

```
event   Q2 EICrecon   Q2 4-vector   Q2 head-on   |   y EICrecon   y 4-vector   y head-on
  2       2.0037        2.0037        2.0273     |    -0.0907      -0.0907      -0.0923
  4       2.1039        2.1039        2.1040     |     0.7733       0.7733       0.7742
```

- The 4-vector form reproduces `InclusiveKinematicsElectron` exactly in every event checked.
- The head-on formula above differs by up to about 1%, because of the crossing angle. The tutorial says the same.
- **JB:** y = `HadronicFinalState.getSigma()` / (2 E_e) equals `InclusiveKinematicsJB.y` exactly.
- **Low y:** at low y the electron method gives negative values (for example −0.09). That is resolution, not a bug, so cut on y before using electron-method x.
- **Small samples:** with 10 events, one event in ten had a badly wrong electron-method Q² (0.09 against 1.86). See `analysis.md` and quote a median.

## Tutorial macros (not run here)

The tutorial's ROOT macros (`PlotDistributions.C`, `BenchmarkReconstruction.C`, `ManualReconstruction.C`, `OptimiseReconstruction.C`) use podio's C++ reader.
- They hard-code 18x275 beams and a 25 mrad crossing angle.
- Their input is `RECO/26.03.0/epic_craterlake/DIS/NC/18x275/minQ2={1,100}/pythia8NCDIS_..._hiDiv_1.0001.eicrecon.edm4eic.root`.
- **verified:** that input still exists on the JLab cache door under `/jlab-osdf-ro/eic/EPIC/volatile/RECO/...`, and Rucio finds the dataset.
- Change the beam energies when you reuse the macros at other energies.

## Bootcamp notebooks (stale data paths)

- **What they do:** pure Python (uproot and awkward) on `ReconstructedChargedParticles` and `MCParticles`. They compute Q² and x from the scattered electron and compare them with truth.
- **Their method is close to the verified one:** proton beam at −0.025 rad, Q² = −q², x = Q²/(2 p·q).
- **stale:** they read `root://dtn-eic.jlab.org//volatile/eic/EPIC/RECO/24.02.0/.../pythia8NCDIS_18x275_minQ2=10_..._hiDiv_1.0000.eicrecon.tree.edm4eic.root`.
  - That host gave "Invalid address" from here.
  - Only `hiDiv_2.*` files remain in that folder on the JLab cache door.
  - The `epic_brycecanyon` geometry of the 23.06.1 notebook is long retired.
  - Swap in a current campaign file from Rucio.
- **Packages:** they need uproot, awkward, numpy, matplotlib and mplhep, all in the image.
