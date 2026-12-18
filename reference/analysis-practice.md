# Doing a physics analysis in ePIC: digest

- **Source:** the Indico tutorial "Getting Started with a Physics Analysis Tutorial", 2025-03-18, https://indico.bnl.gov/event/27123/. It has one slide deck, `ePIC_tutorial_analysis_beyond_extracting_basic_information.pptx` (48 slides, BNL), and a recording linked from the event page.
- **Read:** 2026-12-17, from the slide text. The figures were not read.
- **Checked against:** `eic_xl:26.12.0-stable` for the branch names only. The deck is a method talk; the slides say it is "not a step-by-step tutorial", and they carry no runnable workflow, campaign tag or file path.

## What the deck covers

How to go from EICrecon output to a physics result that a theorist or another experiment can use. Its example is exclusive J/ψ production, e + p → e' + p' + J/ψ at 10x130 GeV, measuring the |t| distribution from the far-forward proton.

## Reading the output (slide 13)

- **verified (branch types):** the TTreeReader pattern on the `events` tree. The deck reads `ReconstructedChargedParticles.momentum.x/y/z` as `TTreeReaderArray<float>` and `ReconstructedChargedParticles.PDG` as `TTreeReaderArray<int>`; in a 26.12 reco file these branches are `float[]` and `int32_t[]`.
- Stream campaign files with `TFile::Open("root://...")` (see `file-access.md`); the plugin's own route is uproot (`analysis.md`).

## The analysis outline (slide 14)

1. **Pick the dataset:** the right campaign, a single process or not, with or without background. At the time no campaign mixed in background; check `is_background_mixed` in Rucio now (`file-access.md`).
2. **List the branches you need:** which detectors see your particles, and whether EICrecon already computes the quantity (for example `InclusiveKinematics*`). Ask the helpdesk when something is missing.
3. **Truth QA:** loop over `MCParticles` and histogram Q², p, pT, η and φ of every particle of interest.
4. **Reconstructed QA:** loop over tracks and clusters.
5. **Acceptance first:** single-particle plots of where particles go and where they are lost. Separate "where particles go" from "how smeared the quantities are". A tip: replace a reconstructed particle by its MC partner to see its location without smearing.
6. **Reconstruct the physics quantities.**
7. **Correct:** acceptance and efficiency, and unfolding where bin migration matters.
8. **Systematics:** vary the cuts, split the data, and compare.

Do the QA steps before any physics plot.

## Frames and the crossing angle (slide 15)

- Reconstructed output is in the **ePIC lab frame**: the electron beam along -z, the proton beam at a **-25 mrad** crossing angle in the opposite direction.
- Nothing undoes the afterburner's effect on reconstructed final-state particles automatically. The deck says there is handling for `MCParticles`. Boosts and rotations to another frame are the analyzer's job, and must be done the same way for MC and reconstructed particles.
- Remove the crossing angle in the final result, so it can be compared with other experiments and theory.
- Roman Pots and the off-momentum detectors are special: their reconstruction uses transfer matrices.
- `inclusive-kinematics.md` has a verified check that a 4-vector electron-method calculation with the 25 mrad crossing angle reproduces EICrecon.

## Far-forward acceptance (slide 12)

| Detector | Acceptance |
|---|---|
| Zero-Degree Calorimeter | θ < 4.0 mrad (η > 6.2) |
| Roman Pots (2 stations) | 0 < θ < 5.0 mrad (η > 6) |
| Off-momentum detectors (2 stations) | 0 < θ < 2.0 to 5.0 mrad (η > 6) |
| B0 detector | 5.5 < θ < 20.0 mrad (4.6 < η < 5.9) |

The central detector covers -3.5 < η < 3.5.

## Purity, efficiency and corrections (slides 22 to 39)

- **PID:** a strict cut gives high purity, a loose one high efficiency. Where species bands overlap, both suffer. Combining detectors helps. Use MC to measure the efficiency at a chosen purity. The example in the deck is from STAR.
- **Acceptance and efficiency:** acceptance is the detector's coverage; efficiency is how often a particle inside it is seen. A simple ratio corrects a 1D distribution only when production is close to isotropic. Polarized and multi-detector analyses need more care. A full unfolding is often the right tool.
- **For |t|:** sum the acceptances of the far-forward subsystems; protons cannot hit two of them at once. Correct with the acceptance ratio. The remaining bin migration needs unfolding; a purity distribution quantifies it.
- **Cross-sections** need the luminosity factor and its uncertainty.

## A full exclusive analysis (slide 43)

For e + p → e' + p' + J/ψ:
1. Keep events with a 4-particle final state that has one particle in the far-forward detectors.
2. Require the other three to be leptons.
3. Find the scattered electron (for example with an E - pz cut).
4. Compute x and Q².
5. Reconstruct the J/ψ mass from the remaining unlike-sign pair, and cut on the mass window.
6. Reconstruct |t|, then correct and unfold.

## Left open by the deck

- Beam effects versus detector effects: the beams have their own momentum spread, which matters for some subsystems. Consult the physics working group.
- Trigger and exclusivity requirements, and backgrounds from the machine and from other processes (for example DVCS against exclusive π⁰).
- The physics working groups are writing common standards: what counts as a good track, cluster or PID probability, the required QA plots, and a systematics checklist.
