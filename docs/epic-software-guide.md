# The ePIC software stack: a guide for users and developers

This guide explains what the ePIC software is made of, how the pieces work together, how to use them for a physics study, and how developers change them. It describes the container image `eic_xl:26.12.0-stable` as of December 2026.

Each command is marked with how it was checked:
- **[checked]**: run or found in that image between 2026-12-16 and 2026-12-18.
- **[docs]**: taken from the official tutorials or repository READMEs, but not yet run here.

---

## In one minute

- **One container holds everything.** All ePIC software ships in one container image, `eic_xl`, and a small launcher, `eic-shell`, starts it. Nobody compiles anything to run a study.
- **A study is four steps.** Each step writes a file that the next step reads:
  1. Generate events, or shoot a particle gun.
  2. Simulate the detector response with `npsim`.
  3. Reconstruct with `eicrecon`.
  4. Analyze the result with ROOT or Python.
- **The files use two data models.** Simulation writes EDM4hep files; reconstruction writes EDM4eic files. Both are ROOT files with one tree, `events`.
- **An image tag fixes every version.** One tag is a consistent set of geometry, simulation and reconstruction. Use a full stable tag such as `26.12.0-stable` and your results can be reproduced.
- **Developers rebuild one piece at a time.** Inside the container you build your own copy of the geometry or the reconstruction, point the environment at it, test, and open a pull request. The container itself never changes.

---

## 1. The pieces and where they live

### Environment

| Piece | Repository | What it does | You touch it when |
|---|---|---|---|
| eic-shell | github.com/eic/eic-shell (served at get.epic-eic.org) | Installs a launcher that starts the container with your folders mounted | You set up a new machine |
| Container image (`eic_xl`) | github.com/eic/containers | Builds the image with Spack. Package versions are pinned in `spack-environment/packages.yaml` | You want to know or change which versions ship |
| EIC Spack packages | github.com/eic/eic-spack | Build recipes for EIC packages, layered on Key4hep's | You package a new tool |

### Detector and simulation

| Piece | Repository | What it does | You touch it when |
|---|---|---|---|
| **epic** (the detector) | github.com/eic/epic | The ePIC geometry: XML "compact" files that hold the parameters, and C++ plugins that build the shapes | You change the detector |
| DD4hep | github.com/AIDASoft/DD4hep | Geometry toolkit that epic is written in; provides `ddsim` | Rarely |
| npsim | github.com/eic/npsim | ePIC's simulation front end. It takes the same options as `ddsim` and adds optical-photon physics for the Cherenkov detectors | You run a simulation |
| Geant4 | geant4.org | Particle transport through matter, used by npsim | Never directly |

### Event input

| Piece | Where | What it does |
|---|---|---|
| Generators | In the image: Pythia8, Sherpa, Herwig, eSTARlight, and others | Produce physics events as HepMC3 files |
| Beam effects | In the image: `runBeamShapeHepMC` (inside Pythia 8) and the afterburner `abconv` (any generator) | Add the crossing angle, divergence and vertex spread to generator output. Campaign files already include them |
| Simulation campaigns | Rucio (`epic:/EVGEN/...`, `epic:/RECO/...`) | Centrally produced generator and reconstructed files, readable without a personal account |

### Reconstruction

| Piece | Repository | What it does | You touch it when |
|---|---|---|---|
| **EICrecon** | github.com/eic/EICrecon | The reconstruction: one plugin per detector, with factories that produce collections | You change reconstruction |
| JANA2 | github.com/JeffersonLab/JANA2 | The framework EICrecon runs on: threads, plugins and `-P` parameters | Rarely |
| algorithms | Ships in the image | Framework-independent algorithm interface used by EICrecon | Rarely |
| ACTS | github.com/acts-project/acts | Track finding and fitting | Rarely |

### Data model

| Piece | Repository | What it does |
|---|---|---|
| podio | github.com/AIDASoft/podio | Generates the C++ and Python data classes from a YAML file, and reads and writes the files |
| EDM4hep | github.com/key4hep/EDM4hep | Common HEP data model; used for simulation output (`MCParticles`, hits) |
| EDM4eic | github.com/eic/EDM4eic | EIC extensions defined in one YAML file: clusters, tracks, reconstructed particles, inclusive kinematics |

### Analysis

ROOT, uproot, awkward, numpy, matplotlib and the XRootD bindings are all in the image **[checked]**. You can read files straight from remote storage.

---

## 2. How the pieces fit together

```
 particle gun            or    generator (Pythia8, ...)  +  beam effects
       |                                   | HepMC3 file (campaign inputs come this way)
       +-----------------+-----------------+
                         v
 npsim     geometry: epic (DD4hep XML + C++ plugins)    physics: Geant4
                         |  sim.edm4hep.root    (EDM4hep: MCParticles, <Detector>Hits)
                         v
 eicrecon  framework: JANA2    code: EICrecon plugins (+ ACTS tracking)    same geometry
                         |  reco.edm4eic.root   (EDM4eic: ReconstructedParticles, tracks,
                         |                       clusters, InclusiveKinematics*, MCParticles)
                         v
 analysis  uproot/awkward or ROOT, reading the tree "events"
```

**Rules that keep the chain consistent:**
1. **Use the same geometry in npsim and eicrecon.** Both read the environment variable `DETECTOR_CONFIG`. Set it once, before both steps **[checked]**.
2. **Match the geometry to the beams.** For physics events, use the beam-matched config, for example `epic_craterlake_10x100` for 10 GeV electrons on 100 GeV protons **[checked]**.
3. **Keep the whole chain in one image tag.** That guarantees the geometry, simulation and reconstruction versions belong together.

---

## 3. Versions: what `26.12.0-stable` means

- **Tags:**
  - `YY.MM.P-stable` is a monthly stable release.
  - `nightly` is rebuilt every day from the latest code; results can't be reproduced later.
  - A floating tag such as `26.12-stable` loads the *main* (development) geometry, not the release **[checked]**. Always use the full tag.
- **What is inside 26.12.0-stable** **[checked]** (`eic-info`, `spack find`):

  | Package | Version | Package | Version |
  |---|---|---|---|
  | epic (default) | 26.12.0 | DD4hep | 1.38 |
  | EICrecon | 1.44.0 | Geant4 | 11.4.1 |
  | EDM4eic | 8.11.0 | ACTS | 47.7.0 |
  | EDM4hep | 1.1.1 | JANA2 | 2026.03.01 |
  | podio | 1.9 | ROOT | 6.40.04 |
  | npsim | 1.9.0 | HepMC3 | 3.3.0 |
  | Pythia8 | 8.316 | uproot | 5.7.1 |

- **Geometry versions:**
  - The image also carries older geometry releases: `/opt/detector/` holds epic 26.08.0, 26.09.0, 26.10.0, 26.11.0, 26.12.0 and `main` **[checked]**. The default is the one that matches the tag.
  - Geometry is tagged every month **[docs]**.
- **Check versions yourself:** run `eic-info` inside the container.

---

## 4. For users: running a study

### 4a. With the epic-helper plugin (recommended)

Ask in plain language, for example:
- "Set up the ePIC software in this folder."
- "Simulate 10 pi+ at 5 GeV in the barrel with reconstruction and tell me the momentum resolution."
- "Run 10 DIS 10x100 events from the campaign HepMC3."

**What the plugin does:**
- It shows a plan and waits for your approval.
- It runs npsim, then eicrecon, then a short analysis.
- It saves everything in `study/<name>/runs/<id>/`, with a `config.json` that records the exact commands, the seed and the image.

Its commands and limitations are in [usage.md](usage.md).

### 4b. By hand

**Start a shell** where the detector libraries are loaded:
- With the plugin: `scripts/epic-run shell`.
- In a plain `eic-shell`: first run `source $DETECTOR_PATH/../../bin/thisepic.sh $DETECTOR_CONFIG`. See pitfall 1 for why.

```bash
# choose the geometry once, for both steps
export DETECTOR_CONFIG=epic_craterlake

# 1. simulate: a particle gun                                               [checked]
npsim --compactFile $DETECTOR_PATH/$DETECTOR_CONFIG.xml -G --gun.particle "pi+" \
  --gun.momentumMin "5*GeV" --gun.momentumMax "5*GeV" \
  --gun.thetaMin "80*deg" --gun.thetaMax "100*deg" --gun.distribution uniform \
  -N 10 --outputFile sim.edm4hep.root

# 1'. or simulate physics events, streamed from campaign storage            [checked]
#     (with DETECTOR_CONFIG=epic_craterlake_10x100 for 10x100 events)
npsim --compactFile $DETECTOR_PATH/$DETECTOR_CONFIG.xml -N 10 \
  --inputFiles "<root:// URL from rucio, see below>" --outputFile sim.edm4hep.root

# 2. reconstruct                                                            [checked]
eicrecon -Pnthreads=1 -Pjana:nevents=10 -Ppodio:output_file=reco.edm4eic.root sim.edm4hep.root
```

**3. Analyze** with Python inside the container **[checked]**:

```python
import uproot, awkward as ak, numpy as np
t = uproot.open("reco.edm4eic.root")["events"]
p = t.arrays(["ReconstructedChargedParticles.momentum.x",
              "ReconstructedChargedParticles.momentum.y",
              "ReconstructedChargedParticles.momentum.z"])
```

**Useful eicrecon options** **[checked]** in the usage text:
- `-Pkey=value` sets a parameter.
- `-c` shows all parameters; `-d file` dumps them to a file; `-l file` loads them.
- `-L` lists every factory, which tells you the collection names.
- `-Pplugins=a,b` loads extra plugins.

### 4c. Finding campaign files

These Rucio commands work inside the container with no personal account **[checked]**:

```bash
rucio did list --short "epic:/EVGEN/DIS/NC/10x100*"         # generator inputs (HepMC3)
rucio did list --short "epic:/RECO/26.*"                     # reconstructed campaign output
rucio replica list file --protocols root --pfns --rses isopenaccess "epic:/EVGEN/DIS/NC/10x100/minQ2=1"
```

The last command prints `root://` URLs. npsim and uproot read them directly and fetch only the events they need. Campaign output is labelled by the software release that made it, so compare like with like.

### 4d. Generating your own events **[checked]**

Use campaign EVGEN files when one fits: they already include beam effects (`reference/production.md` lists what exists). The Pythia 8 DIS campaign file checked here got them inside Pythia: its √s varies from event to event, which the afterburner cannot do.

**Pythia 8 NC DIS, with the plugin:** `epic-run simulate <study> --generate pythia8-dis --beams 10x100 [--q2-min 1] --events 10 --seed 42 --reconstruct`. It runs `runBeamShapeHepMC` (eicSimuBeamEffects, in the image): Pythia 8 with the crossing angle, crab kick, divergence, energy spread and vertex spread applied from the seed, so separate runs are independent. Beams 5x41, 5x100, 10x100, 10x275 and 18x275, `--beam-config hiDiv` (default) or `hiAcc`. The steering file is kept as `generator.cmnd` in the run folder.

**Other generators, by hand:**

1. **Generate HepMC3.** The image has Pythia 8.316 as a library (write a short main program; `reference/event-generators.md` has a verified DIS example), plus EpIC (`epic`), eSTARlight and Sherpa. Herwig needs a library-path workaround (`docs/BUG.md`). BeAGLE, DJANGOH, MILOU, RAPGAP and the other legacy generators are not in the image.
2. **Apply beam effects:** `abconv my.hepmc -o my_ab -f hepmc3 --plot-off`. This adds the 25 mrad crossing angle, the divergence and the vertex spread, but not the √s variation from the energy spread (`reference/beam-effects.md`). Always pass `--plot-off`: the validation plots need more than 2.6 GB of memory. The `abconv` in this image has no seed and repeats one random sequence, so don't merge several abconv'd files (`docs/BUG.md`).
3. **Simulate:** `npsim --compactFile $DETECTOR_PATH/epic_craterlake_10x100.xml --inputFiles my_ab.hepmc ...`, with the beam-matched config.

Reconstructed output is in the ePIC lab frame: the electron beam along -z, the proton beam at -25 mrad. Boosting to another frame is up to you; `reference/analysis-practice.md` summarizes the ePIC analysis tutorial.

### 4e. Another geometry version or configuration

- **Configurations** **[checked]**: `$DETECTOR_PATH` holds 78 configs.
  - `epic.xml`: the default.
  - `epic_craterlake.xml`: the campaign config. It is `epic.xml` plus the flux-return iron.
  - `epic_craterlake_<e>x<p>.xml`: beam-matched variants.
  - Subsystem-only configs such as `epic_bhcal.xml`.
- **An older geometry release** **[checked]**: `source /opt/detector/epic-26.11.0/bin/thisepic.sh epic_craterlake` sets `DETECTOR_VERSION=26.11.0`.
  - This image's eicrecon was built for 26.12.0.
  - To reproduce an older campaign end to end, use the image tag from that month rather than mixing versions.

### 4f. What it costs

- **npsim:** about 2.5 GB of memory, roughly 1 to 2.5 minutes for 10 events.
- **eicrecon:** about 2.7 GB of memory, roughly 30 seconds for 10 events.
- **Scaling:** memory does not grow with event count, and start-up dominates small runs **[checked]**.

---

## 5. For developers: changing the software

**The pattern is the same for every piece:**
1. Inside eic-shell, clone the repository.
2. Build it into a local `install/` folder.
3. Source that install's setup script, so your copy overrides the one in the image.
4. Test, then open a pull request.

The image is read-only and is never modified.

### 5a. The detector geometry (epic) [checked]

**With the epic-helper plugin,** `epic-run dev get epic` clones epic at the image's version into `dev/epic`, `epic-run dev build epic` builds it, `dev overlaps --config <c>` and `dev display --config <c>` check it, and `simulate ... --dev epic` runs on it, refusing a geometry edited since its last build (see [usage.md](usage.md)). The rest of this section is how to do it by hand.

```bash
git clone --branch 26.12.0 https://github.com/eic/epic && cd epic             # the version in your image
cmake -B build -S . -DCMAKE_INSTALL_PREFIX=install
cmake --build build -j4
cmake --install build
source install/bin/thisepic.sh epic_craterlake    # DETECTOR_PATH now points at your build
```

**Measured** for 26.12.0 in the container: about 2 minutes with 2 cores, under 1 GB of memory. A single-subsystem config such as `epic_vertex_only` simulates 10 events in 5 s.

**How the geometry code is organized:**
- **XML compact files** (`compact/`) hold the numbers: dimensions, materials, positions.
  - `epic.xml` includes one file per subsystem.
  - Many changes are XML-only and need no C++.
- **C++ detector plugins** (`src/`) build the shapes. The `type` of each `<detector>` element names its plugin; for example, `epic_VertexBarrel` is declared in `src/BarrelTrackerWithFrame_geo.cpp`.
- **Edit the source, not the install.** Edit files in `compact/` and rebuild. Edits made directly in `install/share/epic` are overwritten by the next build.

**Checking a change:**
- **View it:** `dd_web_display --export $DETECTOR_PATH/$DETECTOR_CONFIG.xml` writes a ROOT geometry file for a web viewer. **[checked]** on `epic_vertex_only.xml`: 2 s, 0.3 GB of memory.
- **Check overlaps:** `python3 scripts/checkOverlaps.py -c $DETECTOR_PATH/epic_vertex_only.xml`. Use the config you changed. It took 26 s for the vertex detector **[checked]**. The script is in the epic repository, not the image, and CI runs it on every pull request.
- **Simulate:** run a few gun events through npsim with your build.

### 5b. Reconstruction (EICrecon) [checked]

#### Changing EICrecon itself

**With the epic-helper plugin,** `epic-run dev get eicrecon` clones EICrecon at the image's version into `dev/EICrecon`, `epic-run dev build eicrecon` builds it, and `simulate ... --reconstruct --dev eicrecon` or `reconstruct <run> --dev eicrecon` runs it, refusing a build edited since it was made (see [usage.md](usage.md)). The rest of this section is how to do it by hand.

```bash
git clone --branch v1.44.0 https://github.com/eic/EICrecon && cd EICrecon   # the version in your image
cmake -B build -S . -DCMAKE_INSTALL_PREFIX=install
cmake --build build -j4
cmake --install build
source install/bin/eicrecon-this.sh               # eicrecon now runs your build
```

**Measured** for v1.44.0 in the container: about 11 minutes with 2 cores, under 1.2 GB per compiler process. After sourcing the script, `eicrecon` and all 40 of its plugins come from your `install/` folder.

**How the code is organized:**
- **Algorithms** (`src/algorithms/...`) do the physics. They don't depend on the framework.
- **Factories** wrap the algorithms, read input collections and produce output collections.
- **One plugin per detector** (`src/detectors/<DET>/`) registers its factories and their default parameters.
- **Parameters** can be changed at run time with no rebuild. For example, `-PEEMC:EcalEndcapNIslandClusters:scaleFactor=0.97`; `eicrecon -c` lists them all.

#### Your own plugin, without rebuilding EICrecon

**With the epic-helper plugin,** `epic-run dev new-plugin <name> [--factory]` writes the two starters shown below, `epic-run dev build <name>` builds them, and `simulate --reconstruct --plugins <name>` runs them, refusing a plugin edited since its last build (see [usage.md](usage.md)). The rest of this section is how to do it by hand.

**Your own analysis plugin [checked]:** you don't need an EICrecon source build for this; the plugin builds against the EICrecon in the image. The tutorial's plugin generator, `eicmkplugin.py`, is no longer in the image, so start from this minimal example. It histograms the momentum of every reconstructed charged particle.

`myPlugin/CMakeLists.txt`:

```cmake
cmake_minimum_required(VERSION 3.24)
project(myPlugin CXX)
set(CMAKE_CXX_STANDARD 20)
find_package(EICrecon REQUIRED)
add_library(myPlugin SHARED myPlugin.cc)
target_include_directories(myPlugin PRIVATE ${EICrecon_INCLUDE_DIR}/EICrecon)
target_link_libraries(myPlugin PRIVATE JANA::jana2_shared_lib EDM4EIC::edm4eic podio::podio ROOT::Core ROOT::RIO ROOT::Hist)
set_target_properties(myPlugin PROPERTIES PREFIX "" SUFFIX ".so")
install(TARGETS myPlugin LIBRARY DESTINATION ${USER_PLUGIN_OUTPUT_DIRECTORY})
```

`myPlugin/myPlugin.cc`:

```cpp
#include <JANA/JApplication.h>
#include <JANA/JEvent.h>
#include <JANA/JEventProcessor.h>
#include <edm4eic/ReconstructedParticleCollection.h>
#include <services/rootfile/RootFile_service.h>
#include <TDirectory.h>
#include <TH1D.h>
#include <cmath>
#include <iostream>
#include <mutex>

class MyProcessor : public JEventProcessor {
  TH1D* m_p = nullptr;
  long m_events = 0;
  std::mutex m_fill_mutex;

public:
  MyProcessor() { SetTypeName(NAME_OF_THIS); }

  void Init() override {
    auto file = GetApplication()->GetService<RootFile_service>()->GetHistFile();
    m_p = new TH1D("myPlugin_p", "charged particles;p [GeV];entries", 50, 0, 10);
    m_p->SetDirectory(file);
  }

  // JANA may call Process from several threads at once: lock while filling shared histograms.
  void Process(const std::shared_ptr<const JEvent>& event) override {
    const auto& particles = *event->GetCollection<edm4eic::ReconstructedParticle>("ReconstructedChargedParticles");
    std::lock_guard<std::mutex> lock(m_fill_mutex);
    for (const auto& p : particles) {
      const auto m = p.getMomentum();
      m_p->Fill(std::sqrt(m.x * m.x + m.y * m.y + m.z * m.z));
    }
    ++m_events;
  }

  void Finish() override {
    std::cout << "myPlugin: " << m_events << " events, " << m_p->GetEntries() << " charged particles, mean p "
              << m_p->GetMean() << " GeV" << std::endl;
  }
};

extern "C" void InitPlugin(JApplication* app) {
  InitJANAPlugin(app);
  app->Add(new MyProcessor);
}
```

Build, install and run it inside eic-shell:

```bash
export EICrecon_MY=$PWD/EICrecon_MY          # set it BEFORE cmake: it decides where the plugin is installed
cmake -B build -S myPlugin && cmake --build build && cmake --install build
eicrecon --list-available-plugins | grep myPlugin
eicrecon -Pplugins=myPlugin -Phistsfile=hists.root -Ppodio:output_file=reco.edm4eic.root sim.edm4hep.root
```

- **Measured:** configure plus build took about 15 s.
- **Output:** the log shows `Loading plugin 'myPlugin' from '.../EICrecon_MY/plugins/myPlugin.so'`. On 10 pi+ at 5 GeV, `hists.root` held `myPlugin_p` with 10 entries and a mean of 5.02 GeV.
- **Load it by name:** `-Pplugins=myPlugin` is required. Plugins in `$EICrecon_MY` are listed, but they don't load automatically.
- **Your histograms** go to the shared file named by `-Phistsfile` (the `RootFile_service`; default `eicrecon.root`), not into the podio output. Pass `-Phistsfile` only when a loaded plugin writes histograms: eicrecon stops on any parameter nothing uses.

**A plugin that makes a new collection [checked]:** a *factory* computes a new collection that other code, or the output file, can use. This one keeps the charged particles above a momentum cut. The cut is a parameter, so you can change it at run time without rebuilding.

`myFactoryPlugin/CMakeLists.txt`:

```cmake
cmake_minimum_required(VERSION 3.24)
project(myFactoryPlugin CXX)
set(CMAKE_CXX_STANDARD 20)
find_package(EICrecon REQUIRED)
add_library(myFactoryPlugin SHARED myFactoryPlugin.cc)
target_include_directories(myFactoryPlugin PRIVATE ${EICrecon_INCLUDE_DIR}/EICrecon)
target_link_libraries(myFactoryPlugin PRIVATE JANA::jana2_shared_lib EDM4EIC::edm4eic podio::podio spdlog::spdlog)
set_target_properties(myFactoryPlugin PROPERTIES PREFIX "" SUFFIX ".so")
install(TARGETS myFactoryPlugin LIBRARY DESTINATION ${USER_PLUGIN_OUTPUT_DIRECTORY})
```

`myFactoryPlugin/myFactoryPlugin.cc`:

```cpp
#include <JANA/JApplication.h>
#include <edm4eic/ReconstructedParticleCollection.h>
#include <extensions/jana/JOmniFactory.h>
#include <extensions/jana/JOmniFactoryGeneratorT.h>
#include <cmath>

struct HighMomentumConfig {
  double pMin = 1.0;  // GeV
};

// Selects reconstructed particles above pMin into a new subset collection.
class HighMomentum_factory : public JOmniFactory<HighMomentum_factory, HighMomentumConfig> {
  PodioInput<edm4eic::ReconstructedParticle> m_in{this};
  PodioOutput<edm4eic::ReconstructedParticle> m_out{this};
  ParameterRef<double> m_pMin{this, "pMin", config().pMin, "minimum momentum [GeV]"};

public:
  void Configure() {}

  void Process(int32_t /*run*/, uint64_t /*event*/) {
    m_out()->setSubsetCollection();
    for (const auto& p : *m_in()) {
      const auto m = p.getMomentum();
      if (std::sqrt(m.x * m.x + m.y * m.y + m.z * m.z) > config().pMin) {
        m_out()->push_back(p);
      }
    }
  }
};

extern "C" void InitPlugin(JApplication* app) {
  InitJANAPlugin(app);
  app->Add(new JOmniFactoryGeneratorT<HighMomentum_factory>(
      "MyHighMomentumParticles", {"ReconstructedChargedParticles"}, {"MyHighMomentumParticles"},
      {.pMin = 1.0}, app));
}
```

Build it the same way as `myPlugin`, then run:

```bash
eicrecon -Pplugins=myFactoryPlugin \
  -PmyFactoryPlugin:MyHighMomentumParticles:pMin=5.0 \
  -Ppodio:output_collections=ReconstructedChargedParticles,MyHighMomentumParticles \
  -Ppodio:output_file=reco.edm4eic.root sim.edm4hep.root
```

- **Measured:** on 10 pi+ at 5 GeV, the default 1 GeV cut kept 10 of 10 particles. `pMin=5.0` kept 6, and the lowest kept momentum was 5.011 GeV.
- **The parameter name starts with the plugin name:** `myFactoryPlugin:MyHighMomentumParticles:pMin`. A mistyped name stops eicrecon with `Parameter '...' appears to be unused. Possible typo?`; `eicrecon -c` lists the exact names.
- **A new collection is only written if you ask for it.** `podio:output_collections` *replaces* the default list, as in the example above.
- **Read the output with the podio reader:** the new collection is a subset collection, so its fields can't be read with plain uproot (see pitfall 6).
- **For more:** EICrecon's own plugins in `src/detectors/` show larger factories and the `plugin_add` macros of `jana_plugin.cmake`.

### 5c. The data model (EDM4eic) [checked]

- **Where it is defined:** the whole model is one YAML file (`edm4eic.yaml`), and podio generates the classes from it.
- **Knock-on effect:** a data-model change is the most disruptive kind. Everything that reads or writes those types, EICrecon first of all, must be rebuilt against it. So build EDM4eic, then rebuild EICrecon against it:

```bash
git clone --branch v8.11.0 https://github.com/eic/EDM4eic && cd EDM4eic     # the version in your image
cmake -B build -S . -DCMAKE_INSTALL_PREFIX=install
cmake --build build -j2 && cmake --install build
cd ../EICrecon                                                                 # your clone, from section 5b
cmake -B build -S . -DCMAKE_INSTALL_PREFIX=install -DCMAKE_PREFIX_PATH=$PWD/../EDM4eic/install
cmake --build build -j2 && cmake --install build
export LD_LIBRARY_PATH=$PWD/../EDM4eic/install/lib:$LD_LIBRARY_PATH          # load your data-model library first
source install/bin/eicrecon-this.sh
```

- **Measured in the container:** EDM4eic took about 4 minutes to build (0.8 GB), and EICrecon about 10 minutes to rebuild.
- **How to check it took effect:** EICrecon's `build/CMakeCache.txt` shows `EDM4EIC_DIR` pointing at your install. `ldd install/lib/EICrecon/plugins/reco.so | grep edm4eic` shows your `libedm4eic.so`. Then reconstruct 10 events as usual.

### 5d. How your change reaches users

```
issue -> branch -> pull request (draft while unfinished)
      -> CI: builds and runs inside eic-shell (plus the overlap check for geometry)
      -> review by a core developer -> merged to main
      -> next nightly image -> next monthly tag (e.g. 27.01.0) -> stable eic_xl image
```

- **Which versions ship:** the image picks up new releases through `spack-environment/packages.yaml` in eic/containers **[docs]**. So "merged" is not the same as "available to users": users get the change with the next stable image.
- **Contribution steps:** these are from the JANA2 tutorial's contributing episode **[docs]**. Coding style is in EICrecon's `CONTRIBUTING.md`, which the epic repository also points to.

---

## 6. Pitfalls

1. **A plain `eic-shell` loses the detector libraries.** **[checked]** on 26.12.0-stable, 26.09.0-stable and nightly.
   - Symptom: npsim fails with `Failed to locate plugin epic_FileLoader`.
   - Cause: the environment setup script runs twice, and the second run drops the epic libraries from the library path.
   - Fix: in a plain eic-shell, run `source $DETECTOR_PATH/../../bin/thisepic.sh $DETECTOR_CONFIG`. epic-helper does this for you. Details are in `docs/BUG.md`.
2. **Tutorials often use `/opt/detector/epic-main/...`.** That loads the development geometry, not the release in your image.
3. **Floating tags (`26.12-stable`) also load main geometry.** Use the full tag.
4. **Many `[error]` lines from eicrecon can be normal.**
   - With gun events you get "No beam electrons/protons found", because there are no beam particles.
   - With DIS at any proton energy except 130 GeV you get "No matrix found with matching beam momentum" (`docs/BUG.md` entry 7).
   - Check the exit code and the event count instead.
5. **Runs leave `calibrations/`, `fieldmaps/` and `gdml/` folders in the working directory.** They are links made by the geometry loader and point into the container, so they look broken on the host. They are harmless.
6. **Some collections can't be read field by field with uproot.**
   - Examples: `InclusiveKinematicsTruth` and `ScatteredElectronsEMinusPz`.
   - They are subset collections: they store only indices, in `<name>_objIdx`.
   - With uproot, use `InclusiveKinematicsTruthBare` and `ReconstructedParticles`. Otherwise use `from podio.reading import get_reader`, which resolves them **[checked]**.
7. **Tutorial data paths go stale.** Old campaign files are removed, and some tutorial hosts no longer resolve. Find current files with Rucio (section 4c).
8. **Ten events is a functional check, not a measurement.** One odd event can double a width. Quote a median and a robust width, and run more events for numbers you will show.

---

## 7. Where to go next

- **Tutorials:** the list is at https://eic.github.io/documentation/tutorials.html. Most useful in order:
  1. Setting up an environment.
  2. Simulations with npsim and Geant4.
  3. Analysis and simulation output.
  4. File access with Rucio.
  5. Simulating detectors with DD4hep (geometry development).
  6. Reconstruction framework (JANA2).
  7. Reconstruction algorithms.
  8. Developing benchmarks.
- **Verified details for each step:** this plugin's `reference/` folder. Start at `reference/README.md`.
- **AI assistants:** the image ships `eic-mcp`, which starts the uproot, xrootd and rucio MCP servers for Claude Code, opencode or Copilot (tutorial: https://eic.github.io/tutorial-mcp/).
  - The servers have no authentication, so don't expose them on a shared machine.
  - Details are in `reference/ai-mcp.md`.

## Sources

**Read 2026-12-17:**
- The tutorials index.
- The DD4hep geometry tutorial, episodes dated 2026-10-06 to 2026-11-05.
- The JANA2 tutorial, episodes dated 2026-07-10 to 2026-11-24.
- The READMEs of eic/epic, eic/EICrecon, eic/containers, eic/eic-spack, eic/eic-shell, eic/npsim and eic/EDM4eic.

**Not reachable:**
- The EICrecon documentation site, which loads only with JavaScript.
- The eic.github.io documentation landing page (404).

**Disagreements between sources:**
- The EICrecon README and the JANA2 tutorial give different install locations. The README's (`install/`) is used here.
- The geometry tutorial checks out an old tag (25.08.0) for its exercise. Use the release you need instead.
