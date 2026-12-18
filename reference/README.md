# Reference library: index

These are dated digests of ePIC documentation. Each file records its source URL, the source's own date, the date we read it, and a status for every command:
- **verified**: run, or found on disk, in the pinned image.
- **on disk**: the file or tool exists in the image, but the command has not been run yet.
- **unverified**: copied from a tutorial and not yet checked.
- **stale**: contradicted by the current image.
- **outdated**, **broken** or **careful**: flagged by the source itself, wrong in the source (also in [BUG.md](../docs/BUG.md)), or a trap worth a warning.

When you need one fact, search the file for the term and read only that section.

## Files

- [epic-software-guide.md](../docs/epic-software-guide.md) is the overview for users. It covers the repositories, how they fit together, the versions in the pinned image, and the developer workflows. Read it first for "how does the ePIC software fit together" questions.

- [tutorial-setting-up-environment.md](tutorial-setting-up-environment.md): eic-shell install, image tags, container layout, and how the detector environment is loaded. Read this first; it includes the gotcha about sourcing the environment twice.
- [simulation-npsim.md](simulation-npsim.md): npsim/ddsim gun and HepMC3 runs, detector configs, and the memory and time cost of one event.
- [reconstruction-eicrecon.md](reconstruction-eicrecon.md): running eicrecon, its options, expected error messages for gun events, and stale tutorial parts.
- [analysis.md](analysis.md): the uproot/ROOT tools in the image, a verified uproot pattern, and the output collection names.
- [file-access.md](file-access.md): Rucio (anonymous group account), XRootD paths, campaign tags compared with software tags.
- [geometry-development.md](geometry-development.md): geometry versions in the image, XML compared with C++ plugins, the local build steps (verified), viewing and overlap checks, and stale tutorial paths.
- [ai-mcp.md](ai-mcp.md): the `eic-mcp` launcher and its uproot, xrootd and rucio MCP servers. They have no authentication, so ask before starting them or writing a client config.
- [eic-skills.md](eic-skills.md): a comparison with the community eic/skills repository, kept for maintainers.
- [data-model.md](data-model.md): the EDM4hep and EDM4eic file layout, the subset-collection trap for uproot (`_objIdx`), the collections the tutorials use, and associations compared with links.
- [inclusive-kinematics.md](inclusive-kinematics.md): the `InclusiveKinematics*` collections, the formulas for each method, a 4-vector electron-method check against EICrecon, and the stale bootcamp data paths.
- [benchmarks.md](benchmarks.md): physics and detector benchmarks with Snakemake and eicweb CI, which tools are in the image, and the tutorial's known errors.
- [event-generators.md](event-generators.md): which generators are in the image (Pythia 8, EpIC, eSTARlight, Sherpa; Herwig needs a workaround), Pythia 8 with EIC beam effects (`runBeamShapeHepMC`, what `simulate --generate` runs), a plain Pythia 8 DIS program, the afterburner (`abconv`) and its traps, and the legacy generators that are not in the image.
- [beam-effects.md](beam-effects.md): the 2021 beam-conditions note: crossing angle, crab cavities, energy spread, divergence, bunch length, the CDR parameter table, and why the afterburner cannot vary √s.
- [production.md](production.md): the epic-prod pages: what a generator file needs to enter a campaign (format, naming, versioning, folders), the dataset request table, and where to ask.
- [faq.md](faq.md): the eic.github.io FAQ: campaign layout, the generator cross-section of a dataset, switching off a decay in npsim (with `--steeringFile`, not the FAQ's `--macroFile`).
- [analysis-practice.md](analysis-practice.md): the March 2025 Indico tutorial on doing a full physics analysis: the outline, the lab frame and the 25 mrad crossing angle, far-forward acceptances, acceptance and efficiency corrections.
- [computing-and-beam-conditions.md](computing-and-beam-conditions.md): BNL and JLab computing resources and accounts, the beam-effects note, and the statement of software principles.

The first five files were read and checked on 2026-12-16, the next ones on 2026-12-17, and [production.md](production.md) on 2026-12-18 (several files gained 2026-12-18 checks, each dated in place), against `eic_xl:26.12.0-stable`. Source dates are given in each file.

Upstream bugs found while checking these sources are recorded in [BUG.md](../docs/BUG.md).

## Coverage

Nothing is waiting to be digested. What was checked, skimmed or left out:

- **All developer steps have now been run once by hand** (2026-12-17): the epic build and eicrecon on a local `epic_craterlake` build, the EICrecon build, user processor and factory plugins, and EDM4eic from source. See [geometry-development.md](geometry-development.md), [reconstruction-eicrecon.md](reconstruction-eicrecon.md) and [data-model.md](data-model.md).
- **Skimmed only:** the scavenger hunt (https://eic.github.io/scavenger-hunt) is a puzzle exercise.
  - Its useful collection names are in [data-model.md](data-model.md).
  - It pins eic-shell `25.08-stable` for some tasks; with this plugin, use the workspace tag instead.
- **Not digested, outdated** (checked 2026-12-17): the dRICH tutorials (their branch ends July 2023, marked "OLD VERSION", ATHENA and brycecanyon era), Indico event 18373 (March 2023, juggler era), and the EOI/UCD material (2020–2021, pre-ePIC detector proposals).
- **Not digested, on purpose:** the getting-started page (onboarding only, covered by [tutorial-setting-up-environment.md](tutorial-setting-up-environment.md)), the per-generator pages' BNL/JLab build recipes (stale for ePIC; summarized in [event-generators.md](event-generators.md)), and the Indico deck's figures.
