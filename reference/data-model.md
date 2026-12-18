# Output data model (EDM4hep, EDM4eic and podio): digest

- **Sources:**
  - https://eic.github.io/tutorial-understanding-sim-output (episodes dated 2026-07-10 to 2026-09-03)
  - https://eic.github.io/tutorial-track-cluster-matching (2026-07-11/12, marked "pre-alpha, not yet taught")
  - https://eic.github.io/scavenger-hunt (2026-07-10/12), used for its collection names only
- **Read:** 2026-12-17
- **Checked against:** `eic_xl:26.12.0-stable`, on our own 26.12 reconstruction of 10 DIS 10x100 events (441 collections)

## File layout

- **verified (run):** each file has a tree `events` with one branch group per collection, plus a tree `podio_metadata`.
  - The map from collection ID to name is in `podio_metadata` → `events___CollectionTypeInfo`. Older files call it `events___idTable` (tutorial).
- **Reconstruction output:** it copies `MCParticles` and the simulated hits (for example `VertexBarrelHits`), and adds everything EICrecon produced.
  - **verified (run):** not every subsystem's simulated hits are copied by default. `HcalBarrelHits` is absent from our 26.12 output, while `HcalBarrelRawHits`, `HcalBarrelRecHits` and `HcalBarrelClusters` are present.
- **Branches with a leading `_`** hold the relations of each object, such as `_CentralCKFTrajectories_measurementChi2` and the link `from` and `to` indices.

## Subset collections: the main uproot trap

- **verified (run):** several important collections are podio *subset collections*. They store only an index branch, `<name>_objIdx`, that points into another collection:
  - `InclusiveKinematicsTruth`;
  - `ScatteredElectronsTruth` and `ScatteredElectronsEMinusPz`;
  - `CentralTrackerMeasurements`.

  A plain uproot read of `ScatteredElectronsEMinusPz.energy` finds nothing.
- **verified (run):** the podio reader resolves them:
  ```python
  from podio.reading import get_reader          # inside eic-shell; don't use python3 -I, which drops PYTHONPATH and hides ROOT
  for frame in get_reader("reco.edm4eic.root").get("events"):
      e = frame.get("ScatteredElectronsEMinusPz")      # a ReconstructedParticle subset
      k = frame.get("InclusiveKinematicsTruth")
  ```
  It agrees with uproot: `InclusiveKinematicsTruth` Q² read through podio equals `InclusiveKinematicsTruthBare.Q2` read through uproot.
- **With uproot:** use the full collections, for example `InclusiveKinematicsTruthBare` and `ReconstructedParticles`. Or follow the `_objIdx` indices yourself.

## Collections used by the tutorials (present in 26.12 output unless noted)

- **Truth:** `MCParticles` (`PDG`, `generatorStatus`, where 1 means a stable particle sent into the detector simulation; `momentum.x/y/z`), and `GeneratedJets`.
- **Hits and digitization:**
  - `VertexBarrelHits` holds the simulated hits;
  - `SiBarrelVertexRawHits` holds `edm4eic::RawTrackerHit`;
  - `SiBarrelVertexRawHitLinks` holds the links from raw hits to simulated hits.
- **Tracking:**
  - `CentralCKFTracks` and `CentralCKFTrajectories`, from the ACTS combinatorial Kalman filter;
  - `CentralCKFTrackAssociations` and `CentralCKFTrackLinks`;
  - `CentralTrackerMeasurements`, a subset collection.
- **Calorimetry:**
  - `EcalBarrelClusters`, `EcalEndcapNClusters` and `EcalEndcapPClusters`;
  - track-to-cluster matches `EcalBarrelTrackClusterMatches`, `EcalEndcapNTrackClusterMatches` and `EcalEndcapPTrackClusterMatches`, made by EICrecon's track projections.
- **Particles:**
  - `ReconstructedParticles` and `ReconstructedChargedParticles`;
  - the truth matching collections `ReconstructedParticleAssociations`, `ReconstructedChargedParticleAssociations`, `ReconstructedParticleLinks` and `ReconstructedChargedParticleLinks`.
- **DIS:** `InclusiveKinematics{TruthBare,Electron,JB,DA,Sigma,ESigma}`, `HadronicFinalState`, and the subsets listed above (see `inclusive-kinematics.md`).
- **Not in our DIS 10x100 output:** `ReconstructedFarForwardZDCNeutrals`, which the scavenger hunt uses with an 18x275 u-channel file. The 26.12 output has `EcalFarForwardZDC*` and `HcalFarForwardZDC*` clusters instead. Not checked on 18x275.

## Associations and links

- **Truth matching:** `Associations` (`getSim()` and `getRec()`) and `Links` (`getFrom()` and `getTo()`, plus a weight) both connect reconstructed objects to `MCParticles`.
  - The tutorial says associations are being deprecated in favour of links.
  - Prefer the `*Links` collections in new code.
- **Matching by index:** the benchmark macros match reconstructed particles to MC particles through `_ReconstructedChargedParticleLinks_from.index` and `_ReconstructedChargedParticleLinks_to.index`, never by array order (see `benchmarks.md`).

## Reading in C++ (tutorial, not run here)

```cpp
podio::ROOTReader reader; reader.openFile(in_file);
while (auto entry = reader.readNextEntry(podio::Category::Event)) {
  auto frame = podio::Frame(std::move(entry));
  auto& tracks = frame.get<edm4eic::TrackCollection>("CentralCKFTracks");
}
```

The EDM4eic headers are under `/opt/local/include/edm4eic` (tutorial). The doxygen reference is https://eic.github.io/EDM4eic/.

## Building EDM4eic from source (verified, 2026-12-17)

- **Source:** EDM4eic v8.11.0, commit 2ae1454 (2026-11-04), the version in the image.
- **Build:** configure took 9 s, and the build 3 min 39 s with `-j2`, peaking at 0.8 GB. The install tree is 19 MB, with `libedm4eic.so`, `libedm4eicDict.so`, `libedm4eicPodioArrow.so` and the CMake config.
- **EICrecon against it:** EICrecon v1.44.0, configured with `-DCMAKE_PREFIX_PATH=<edm4eic>/install`, picked up the local EDM4eic (`EDM4EIC_DIR` in `CMakeCache.txt`). The rebuild took 10 min 13 s with `-j2`, peaking at 1.2 GB.
- **At run time:** with `LD_LIBRARY_PATH` prepended by `<edm4eic>/install/lib` and `eicrecon-this.sh` sourced, `ldd reco.so` resolves `libedm4eic.so` to the local install. 10 events took 28 s at 2.6 GB, and the output had 10 entries and 7961 branches (every field counted), as with the image's eicrecon.
- **Not tested:** whether the local library also loads without the `LD_LIBRARY_PATH` line.

## Python packages in the image

**verified (run):** `particle`, `mplhep`, `fsspec_xrootd`, `hist`, `vector`, `pandas`, `podio` and `snakemake` all import. You don't need the tutorials' `pip install` steps inside eic-shell.

## Stale

- **stale:** the sim-output tutorial's input folder, `.../RECO/26.02.0/epic_craterlake/SINGLE/e-/10GeV/130to177deg/`, still exists, but it is empty: campaigns roll over and old files are removed.
- **stale:** its server, `root://dtn-eic.jlab.org/` with `/volatile/...`, gave "Invalid address" from here. Use the JLab cache door in `file-access.md`, or Rucio.
- **outdated, flagged by the tutorial itself:** `getSimID()` and `getRecID()` on associations, and `Cluster.shapeParameters`.
