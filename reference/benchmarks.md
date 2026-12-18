# Developing benchmarks: digest

- **Source:** https://eic.github.io/tutorial-developing-benchmarks (episodes dated 2026-07-10 to 2026-10-06)
- **Read:** 2026-12-17
- **Checked against:** `eic_xl:26.12.0-stable`, for the tools and input files only. The tutorial's workflow was not run.

## What a benchmark is

- An analysis that runs automatically on new software or campaign output and reports pass or fail.
- **Where they live:**
  - Physics benchmarks are in https://github.com/eic/physics_benchmarks.
  - Detector benchmarks are in https://github.com/eic/detector_benchmarks.
  - Each benchmark is a folder, `benchmarks/<name>/`; existing ones include `dis`, `dvcs`, `dvmp`, `demp`, `tcs`, `u_omega`, `diffractive_vm` and `backgrounds`.
- **How CI runs them:**
  - The CI runs on the eicweb GitLab. A GitHub pull request shows the result as the check `eicweb/physics_benchmarks (epic_craterlake)`.
  - Each benchmark has a `config.yml` with jobs `<name>:compile`, `<name>:simulate` and `<name>:results`. They extend `.phy_benchmark` and run in the stages compile, simulate and collect.
  - The top-level `.gitlab-ci.yml` includes that `config.yml` and lists `<name>:results` in the summary job.

## Building one, as the tutorial does

1. **Analysis script:** a ROOT macro, for example `analysis/uchannelrho.cxx`. It reads EDM4eic with uproot-style branch access. It matches reconstructed particles to truth through `_ReconstructedChargedParticleLinks_from.index` and `_ReconstructedChargedParticleLinks_to.index`, not by array order.
2. **Snakemake workflow (`Snakefile`):**
   - fetch the campaign files with `xrdcp`;
   - run the analysis on each file;
   - merge the results with `hadd`;
   - make the plots.

   Run it locally, for example with `snakemake --cores 2 <target>`.
3. **Simulate stage:** `ddsim ... --compactFile ${DETECTOR_PATH}/${DETECTOR_CONFIG}.xml --inputFiles <EVGEN hepmc3> ...`, then `eicrecon <sim> -Ppodio:output_file=<reco>`. `USE_SIMULATION_CAMPAIGN=true` switches to campaign files instead.
4. **Status flag:** call `common_bench::Test` and `common_bench::write_test` (header `common_bench/benchmark.h`) to write `benchmark_output/<name>.json`, which holds a target such as `"0.9"`. Then `collect_tests.py <name>` collects the results in CI.
5. **Figures:** add a short LaTeX explainer (`bench.tex`) compiled with tectonic.
6. **Submit:** commit on a branch named `pr/<name>_<lastname>` and open a pull request.

## Verified (2026-12-17)

- **Tools in the image:** `snakemake`, `hadd`, `rootls`, `xrdcp`, `podio-dump`, `ddsim` and `eicrecon` are all present.
- **Not in the image:** `collect_tests.py` and the `common_bench` header. They come from the benchmarks repositories and CI, so local runs need a clone of the benchmark repository.
- **The tutorial's inputs still exist** on the JLab cache door:
  - `RECO/25.10.2/epic_craterlake/EXCLUSIVE/UCHANNEL_RHO/10x100/rho_10x100_uChannel_Q2of0to10_hiDiv.0020.eicrecon.edm4eic.root`;
  - its generator input, `EVGEN/EXCLUSIVE/UCHANNEL_RHO/10x100/rho_10x100_uChannel_Q2of0to10_hiDiv.hepmc3.tree.root`.

## Known problems in the tutorial pages

- Episode 01: the text says file index 0005, but the command downloads 0000. The text also says `../../sim_output`, while the rule writes `sim_output`.
- Episode 03:
  - the `simulate.sh` existence check is inverted (it prints "does not exist" when the file exists);
  - the final `config.yml` shows two `script:` keys in one job;
  - the results stage uses a 45-file output that the earlier steps never produce.
- Episodes 03–04 mix `plot_benchmark.C` with `plot_rho_physics_benchmark.C`, and `your_bench` with `your_benchmark`.
- `DETECTOR_PATH` and `DETECTOR_CONFIG` are used but never set. Inside eic-shell they come from `thisepic.sh`, which needs the double-sourcing fix in `tutorial-setting-up-environment.md`.
