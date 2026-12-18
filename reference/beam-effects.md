# Beam effects for EIC simulation: digest

- **Source:** J. Adam, E.-C. Aschenauer, M. Diefenthaler, Y. Furletova, J. Huang, A. Jentsch, B. Page, "Accelerator and beam conditions critical for physics and detector simulations for the Electron-Ion Collider", note dated July 11, 2021 (26 pages), https://github.com/eic/documents/blob/master/reports/general/Note-Simulations-BeamEffects.pdf, linked from the beam-conditions page (see `computing-and-beam-conditions.md`).
- **Read:** 2026-12-17
- **Status:** the physics and the two implementations are still the ones in use; `runBeamShapeHepMC` (its PYTHIA-8 method) is in the 26.12.0 image and was run (`event-generators.md`). The **numbers are from the 2021 CDR** tables 3.3–3.5 and may be superseded: the tool in the image now has more beam settings (for example 10x130, 10x250, early science) than the note.

## The effects (section 2)

| Effect | What it does | Size (CDR, hiDiv; table below) |
|---|---|---|
| Crossing angle | Hadron beam gets px = pz·sin θ and loses pz·(1 − cos θ); the solenoid follows the electron beam, so the central detector sees it all on the hadron side. Azimuthal acceptance asymmetry near η ≈ 4. | 25 mrad at IP6, 35 mrad at IP8 |
| Crab cavities | A transverse kick proportional to the particle's z in the bunch, which rotates the hadron bunch at the IP; smears the apparent angles and the vertex x. | depends on βcrab (1300/500/200 m for 275/100/41 GeV) |
| Energy spread | Gaussian Δp/p on each beam; varies √s event by event. | 1e-4 to 1e-3 (table below) |
| Angular divergence | σθ = √(ε/(β*γ)); a small random pT on each beam. | 100–400 µrad (table below) |
| Bunch length | Extended vertex z; the vertex detector measures the true vertex. | 6–7.5 cm hadrons, 0.7–0.9 cm electrons |

Rule of thumb from the note: **high divergence** (small β*) gives more luminosity but worse low-pT acceptance at the Roman pots; **high acceptance** (large β*) the reverse. `hiDiv` and `hiAcc` in `runBeamShapeHepMC` and `abconv` are these two settings.

## Table 4 (CDR 3.3, high divergence), as in the note

| Beam | Emittance h/v (nm) | β* h/v (cm) | Δθ h/v (µrad) | Bunch length (cm) | Δp/p |
|---|---|---|---|---|---|
| p 275 GeV | 18 / 1.6 | 80 / 7.1 | 150 / 150 | 6 | 6.8e-4 |
| e 18 GeV | 24 / 20 | 59 / 5.7 | 202 / 187 | 0.9 | 10.9e-4 |
| p 41 GeV | 44 / 10 | 90 / 7.1 | 220 / 380 | 7.5 | 10.3e-4 |
| e 5 GeV | 20 / 3.5 | 196 / 21 | 101 / 129 | 0.7 | 6.8e-4 |

The steering files of eicSimuBeamEffects carry the per-beam values actually used (`epic_stage.py`'s `BEAM_SPREAD` copies them).

## Two implementations (section 3)

1. **PYTHIA-8 `BeamShape`** (the eicSimuBeamEffects code, `runBeamShapeHepMC`): a `pick()` override sets both beams' momentum deviations and the vertex (x, y, z, t). The vertex comes from sampling both particles' z in their bunches, propagating until they overlap, then a Gaussian x/y overlap width, then rotating into the detector frame (z along the electron beam). Includes the energy spread, so √s varies.
2. **Generator-agnostic afterburner** (`abconv`): boosts and rotates a head-on generator event into the lab frame. It **cannot vary √s**: Lorentz-invariant quantities stay as generated, so the energy-spread effect is missing. The note expects this to matter for exclusive or near-threshold channels; for those, vary the beam energy in the generator or mix files at several energies.
3. **Comparison:** for SIDIS at 18x275 (25 mrad) and 5x41 (35 mrad), final-state η and φ agree within 1 % between the two methods with O(1M) events.

## Frames and signs

- The electron beam travels along −z; the hadron beam along +z rotated by the crossing angle in x.
- eicSimuBeamEffects takes the crossing angle as **−0.025 rad** for IP6 (its README); the produced proton has px ≈ −2.5 GeV at 100 GeV. epic-run passes −0.025.
- Read the note's own frame definitions before mixing its formulas with ePIC's: with the electron along −z, its stated axes are left-handed unless x is flipped.

## What epic-helper uses from this

- `simulate --generate pythia8-dis` runs the PYTHIA-8 method with the CDR spreads, so generated runs carry all five effects and are seedable.
- The particle gun gets no beam effects (`event-generators.md`); say so when a user's gun study depends on them.
