# Event generators and the afterburner: digest

- **Source:** https://eic.github.io/software/mcgen.html and its generator pages (`pythia6.html`, `beagle.html`, `djangoh.html`, `milou.html`, `rapgap.html`, `pepsi.html`, `elspectro.html`). None shows a date. Also the afterburner README, https://github.com/eic/afterburner, and eicSimuBeamEffects, https://github.com/bspage912/eicSimuBeamEffects (`Pythia8/README.md`, `PythiaBeamShapeHepMC.cxx`, `eicBeamShape.cxx`, `steerFiles/`; last commit 2026-07-26).
- **Read:** 2026-12-17 and 2026-12-18
- **Checked against:** `eic_xl:26.12.0-stable` through `epic-run exec`

## What the image has (verified, 2026-12-17)

| Generator | In the image | How to call it |
|---|---|---|
| Pythia 8.316 | library and examples | `pythia8-config`; write a small main program (below). There are no Python bindings (`import pythia8` fails). |
| afterburner 0.2.1 | yes | `abconv` (reports `--version` 0.1.3) |
| EpIC 1.1.8 (exclusive processes: DVCS, TCS, DVMP) | yes | `epic`. This is the EpIC generator, not the ePIC detector. |
| eSTARlight 1.2.0 | not on `PATH` | `/opt/software/linux-x86_64_v2/estarlight-1.2.0-*/bin/e_starlight` |
| Sherpa 3.0.3 | yes | `Sherpa` |
| Herwig 7.3.0 | **broken** | `Herwig` fails with `libThePEG.so.30: cannot open shared object file`. It runs with `LD_LIBRARY_PATH=$(ls -d /opt/software/linux-x86_64_v2/thepeg-*)/lib/ThePEG:$LD_LIBRARY_PATH`. See `docs/BUG.md`. |
| MadGraph5_aMC 2.9.20, EvtGen 02.02.03, PHOTOS 3.64 | packages | not on `PATH` by name; not checked further |
| LHAPDF 6.5.5 | yes | `lhapdf list --installed`; the PDF sets come from `LHAPDF_DATA_PATH=/cvmfs/sft.cern.ch/lcg/external/lhapdfsets/current` |
| HepMC 2.06.11, HepMC3 3.3.0, `sanitize_hepmc3`, `runBeamShapeHepMC`, eic-smear 1.2.3 | yes | tools around generator files |
| BeAGLE, DJANGOH, MILOU, RAPGAP, PEPSI, PYTHIA6 (eRHIC), elSpectro, Sartre, TOPEG | **no** | not in the image |

- **Campaign inputs are the easy path.** The central campaigns already provide HepMC3 files with beam effects applied, and npsim streams them (see `simulation-npsim.md` and `file-access.md`). Generate your own only when no campaign sample fits.

## Pythia 8 DIS to HepMC3 (verified, 2026-12-17)

A minimal NC DIS program. It compiled in 8 s and made 20 events in 3 s.

```cpp
#include "Pythia8/Pythia.h"
#include "Pythia8Plugins/HepMC3.h"
#include <cstdlib>
using namespace Pythia8;
// Pythia puts beam A (proton) along +z and beam B (electron) along -z: the ePIC convention.
int main(int, char** argv) {
  Pythia p;
  for (const char* s : {"Beams:idA = 2212", "Beams:idB = 11", "Beams:eA = 100", "Beams:eB = 10",
                        "Beams:frameType = 2", "WeakBosonExchange:ff2ff(t:gmZ) = on",
                        "PhaseSpace:Q2Min = 10", "SpaceShower:dipoleRecoil = on",
                        "PDF:lepton = off", "TimeShower:QEDshowerByL = off",
                        "Random:setSeed = on", "Random:seed = 42", "Next:numberCount = 0"})
    p.readString(s);
  if (!p.init()) return 1;
  Pythia8ToHepMC out(argv[2]);
  for (int i = 0, n = std::atoi(argv[1]); i < n;) { if (!p.next()) continue; out.writeNextEvent(p); ++i; }
  p.stat();
}
```

```bash
g++ -O1 dis.cc $(pythia8-config --cxxflags --libs) $(HepMC3-config --cflags --libs) -o dis
./dis 20 dis.hepmc
```

- The output beams are head-on: the proton at (0, 0, +100) GeV and the electron at (0, 0, -10) GeV. Run the afterburner before simulation.
- `$(ls -d /opt/software/linux-x86_64_v2/pythia8-8.316-*)/share/Pythia8/examples/` holds the official examples. `main164.cc` with `main164dis.cmnd` is a DIS merging example that needs an LHEF input file, so it is not a quick start.

## Pythia 8 with EIC beam effects: `runBeamShapeHepMC` (verified, 2026-12-18)

This is what `epic-run simulate --generate pythia8-dis` runs. Prefer it to Pythia + `abconv` for DIS: its beam effects come from the Pythia seed.

- **What it is:** eicSimuBeamEffects 1.1 in the image (`/opt/software/linux-x86_64_v2/eicsimubeameffects-1.1-*/bin/runBeamShapeHepMC`, on `PATH`). A Pythia 8 main program with a custom `BeamShape` (`eicBeamShape`) that applies the crossing angle, crab-cavity kick, angular divergence, energy spread and vertex spread (CDR tables 3.3 and 3.4). The campaign file names `..._beamEffects_xAngle=-0.025_hiDiv_...` point to this tool. **verified (run, 2026-12-18):** the campaign file `pythia8NCDIS_10x100_minQ2=1_..._hiDiv_1.hepmc3.tree.root` has no `ab_*` (afterburner) attributes, and its √s varies from event to event (rms 0.033 GeV over 20 events), as in `runBeamShapeHepMC` output (0.032 GeV) and unlike abconv output (fixed √s).
- **Usage (README):** `runBeamShapeHepMC <steering> <config> <hadron E> <lepton E> <x-angle> <out.hist.root> <out.hepmc>`. Config 1 is hiDiv, 2 hiAcc, 3 eA. The x-angle is in radians and **negative** for IP6: `-0.025`. Coordinates: x toward the ring center, y up, z along the hadron beam.
- **Steering:** a Pythia command file. Its `Beams:sigma*` momentum spreads and `Beams:sigmaVertexX/Y` must match the beams; the repository's `steerFiles/dis_eicBeam_<hiDiv|hiAcc|eA>_<e>x<p>[_<q2>]` hold them (the Q² bins share the same values). epic-run copies the values for 5x41, 5x100, 10x100, 10x275 and 18x275 (hiDiv, hiAcc) into `scripts/epic_stage.py`. The repository also has 9x130, 10x130, 5x130, 9x275 and 10x250 (early-science settings, copies of nearby beams); the program also accepted 10x130, 10x250 and 5x130 here (3 events each, run with the 10x100 spreads, so only the energies were tested).
- **verified (run):** 10x100 hiDiv, 20 events, 2.5 s, 1.6 GB peak. Output is HepMC3 ascii with run attributes `eic_crossing_angle -0.025`, `eic_crossing_angle_y 0.0001`, `eic_div_acc 1`. The beam proton was (-2.507, +0.055, 100.002) GeV, the electron (-0.001, 0.0004, -9.993) GeV.
- **verified (run): seedable.** `Random:seed = 42` twice gives byte-identical files; seeds 42 and 43 give different beams (proton px -2.5074 vs -2.4987 GeV) and vertices (event 1 at (-0.284, -0.006, -17.15) mm vs (0.094, 0.008, 28.23) mm). Pythia's maximum seed is 900000000.
- **Trap, verified:** the program skips an event when `pythia.next()` fails (`continue`), so the file can hold fewer events than requested: 999 of 1000 at 10x100 (`Pythia::next: parton+hadronLevel failed; giving up`). epic-run generates 2 % + 5 extra events, requires at least the requested number, and npsim takes the first N.
- **verified (run), all settings epic-run offers:** hiDiv and hiAcc at 5x41, 5x100, 10x100, 10x275 and 18x275, 5 events each, about 2.1 s and 1.6 GB each. `eic_div_acc` matched the config, the proton beam had px ≈ −0.025·p (−1.03, −2.51, −6.89 GeV at 41, 100, 275 GeV), and electron-method Q² from the generator record stayed in range (`--q2-min 10 --q2-max 100` at 18x275 gave 10.2 to 29 GeV² over 5 events).
- **verified (run), the epic-run chain:** `simulate gentest --generate pythia8-dis --beams 10x100 --events 3 --seed 42 --reconstruct`: generate 2.2 s, npsim 74 s, eicrecon 34 s, all 3 events; `analyze` gave electron-method Q² against truth. reconstruct.log has the far-forward `No matrix found` errors (`../docs/BUG.md` entry 7).
- **Physics settings** (from the repository's DIS steering): `PDF:pset = 2` (CTEQ5L), `WeakBosonExchange:ff2ff(t:gmZ) = on`, `SpaceShower:dipoleRecoil = on`, `SpaceShower:pTmaxMatch = 2`, `PhaseSpace:pTHatMinDiverge = force 0.01`, `PartonLevel:MPI = off`, `PDF:lepton = off`. These are LO NC DIS without QED radiative corrections.

## Afterburner: `abconv` (verified, 2026-12-17)

Use it for HepMC files from other generators. For Pythia DIS, `runBeamShapeHepMC` above is better: abconv in this image repeats one random sequence.


- **What it does:** it reads a HepMC file and applies the crossing angle, crab kick, beam divergence and vertex spread for the chosen machine setup by boosting and rotating each event.
- **verified (run, 2026-12-18): √s stays fixed.** The beam energies change from event to event (proton 100.019 to 100.020 GeV), but √s of the two beams is exactly the generated 63.2518 GeV in every event, so the energy spread's effect on √s is missing (`beam-effects.md`).
- **verified (run):** `abconv dis.hepmc -o dis_ab -f hepmc3 --plot-off` processed 20 events. The proton beam became (-2.53, +0.024, 99.99) GeV, which is the -25 mrad horizontal crossing angle and the +0.1 mrad vertical tilt. The electron got a mrad-level divergence. The event carries attributes such as `ab_afterburner_is_used 1` and `ab_crossing_angle 0.025`.
- **verified (help text in the image):**
  - `-o` takes a base name without extension.
  - `-p` takes a preset: 0 is IP6 high divergence (default), 1 is IP6 high acceptance, 2 is IP6 eAu, and 3 to 5 are the same for IP8. A preset reads the beam energies from the file.
  - A named setting fixes the energies instead: `ip6_hidiv_{41x5,100x5,100x10,275x10,275x18}`, `ip6_hiacc_<same>`, `ip6_eau_{41x5,110x5,110x10,110x18}`, and the `ip8_` versions.
  - `-i` takes the input format (`auto` by default). `-f` takes the output format: `treeroot` (default **in this image**), `root`, `hepmc3`, `hepmc2`, `dot` or `none`. The README says `hepmc3` is the default; the image disagrees.
  - Other flags: `-s`/`-e` (first and last event), `-l` (limit), `--ab-off`, `--plot-off`, `--exit-ca` (stop if the input already has a crossing angle above 1 mrad).
  - **No `--seed` in this image** (`abconv: The following argument was not expected: --seed`, exit 109). The README's `--seed` belongs to a newer version.
- **Trap, verified:** without `--plot-off`, the validation plots used **more than 2.6 GB** even for 20 events and ended in `std::bad_alloc` under a 3 GB limit, writing no events. Under a 2 GB systemd scope the whole scope was killed silently. Always pass `--plot-off` unless you need the plots and have the memory.
- **Trap, verified: a fixed random sequence.** Two runs on the same file give byte-identical output, and two *different* Pythia samples get the same beam effects event by event: event 1's vertex is (-0.0571, -0.0038, 9.2401) mm in both, event 2's (-0.0541, 0.0003, 8.1888) mm in both. One run is reproducible, but several runs merged repeat the same vertex and beam-kick sequence. See `docs/BUG.md`.
- **verified (run):** the named preset `-p ip6_hidiv_100x10` gives the same beams as the default preset on a 10x100 file.
- **unverified (README):** IP8 is a copy of IP6 with a 35 mrad crossing angle.
- **Particle gun:** beam effects cannot be switched on in the npsim gun (FAQ). They need HepMC input.
- **verified (run):** npsim reads the afterburner output directly. `npsim --compactFile $DETECTOR_PATH/epic_craterlake_10x100.xml -N 2 --random.seed 7 --inputFiles dis_ab.hepmc --outputFile dis_ab.edm4hep.root` took 63 s and peaked at 2.4 GB. The simulated `MCParticles` keep the tilted proton beam (px = -2.53 GeV) and the shifted vertex.

## Generators not in the image (from eic.github.io, not run)

These pages describe the BNL/JLab-era (pre-ePIC) setup. Their build and run commands use `$EICDIRECTORY`, `/afs/rhic`, `/u/group/ldgeom` and old cvmfs paths, which this image does not have. They produce text event files in each generator's own format (for example `PYTHIA EVENT FILE`), converted with eic-smear's `BuildTree`. Treat every command on them as **stale** for ePIC.

- **PYTHIA6 with radiative corrections** (`pythiaeRHIC`, RADGEN): e-p and e-A DIS and photoproduction. Code: https://gitlab.com/eic/mceg/PYTHIA-RAD-CORR. Needs gfortran, LHAPDF5 and CERNLIB.
- **BeAGLE:** e-A with DPMJet, PYTHIA6 and nuclear PDFs. Code: https://github.com/eic/BeAGLE. Campaign files exist under `EVGEN` and in Rucio (for example `epic:/RECO/26.07.3/epic_craterlake/DIS/BeAGLE1.03.02-5.0/eAg/9x115/q2_10to100`, see `file-access.md`).
- **DJANGOH:** NC and CC DIS with QED and QCD radiative corrections (HERACLES with LEPTO). Manuals in https://github.com/eic/documents. A `Djangoh` folder exists under the campaign `EVGEN`.
- **MILOU:** DVCS with NLO GPDs, Fortran, 32-bit only. Code: https://gitlab.com/eic/mceg/milou.
- **RAPGAP 3.302:** DIS and diffraction. Code: https://gitlab.com/eic/mceg/RAPGAP-3.302. The page advises against 3.303.
- **PEPSI:** polarized DIS on LEPTO 6.5. The page itself recommends DJANGOH for polarized studies.
- **elSpectro:** meson spectroscopy in electro- and photoproduction. Code: https://github.com/dglazier/elSpectro. It needs ROOT 6 with Minuit2 and a local build.
- **External links only:** EpIC (https://pawelsznajder.github.io/epic/, in the image), TOPEG, eSTARlight (https://github.com/eic/estarlight, in the image) and Sartre (https://sartre.hepforge.org, not in the image).
- **Project eAST:** https://eic.github.io/east/, a Geant4 simulation toolkit, not a generator.
