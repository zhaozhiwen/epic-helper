# eic/skills repository: comparison digest

- **Source:** https://github.com/eic/skills (README, layout, all 8 skill files, `.claude-plugin/plugin.json`, LICENSE). The newest commit is dated 2026-11-10 (PR #10); 15 commits on `main`.
- **Read:** 2026-12-17. **Tested as a new user:** 2026-12-18 (see [New-user test](#new-user-test-2026-12-18)).
- **Purpose of this digest:** to know what the community effort covers, where it overlaps with epic-helper, and what can be reused. It is not instructions for this plugin.

## What it is

- A shared repository of tool-agnostic agent and skill definitions for the EIC community. It packages them for Copilot CLI, Claude Code (`.claude-plugin/`), Codex (`.codex-plugin/`) and Cursor.
- **Skills are YAML** (`apiVersion: eic.ai/v1`, `kind: Skill`, all at version 1.0.0), not `SKILL.md` files.
  - `skills/core/`: `issue-triage`, `pr-review`, `release-notes`.
  - `skills/eic/`: `geometry-validation`, `lambda-fit`, `plotting-and-qa`, `recon-log-investigation`, `simulation-config-audit`.
- **Inconsistencies seen:**
  - `.claude-plugin/plugin.json` says MIT, but `LICENSE` is Apache-2.0.
  - The manifest points at `./copilot-plugin/skills/`, while the YAML skills are in `skills/`. Claude Code loads the 8 `SKILL.md` files in the copilot folder, which repeat the YAML content.

## Skill by skill

- **Generic process skills** (`issue-triage`, `pr-review`, `release-notes`, `plotting-and-qa`, `recon-log-investigation`, `simulation-config-audit`, `geometry-validation`): procedures and constraints only. They name no commands, no image tag and no versions.
- **`lambda-fit`** is the only concrete skill. It fits the Lambda0 → p pi- mass through the uproot MCP server:
  - 80 bins over [1.08, 1.16] GeV, fitted with a Gaussian plus a second-order polynomial;
  - acceptance: |mu − 1.115683| < 5 MeV, sigma in [1, 5] MeV, chi2/ndf in [0.5, 1.5], and stop below 50 entries.
  - It hard-codes campaign 26.04.1, a BeAGLE eCu dataset and a BNL XRootD door, so it goes stale when campaigns change.
- **Stale paths:** none found. None of the skills source `/opt/detector/epic-main`, use `eicmkplugin.py` or pin an old tag.

## Compared with epic-helper

| | eic/skills | epic-helper |
|---|---|---|
| Scope | Generic dev-process skills, plus one MCP analysis recipe | Run the ePIC stack end to end: setup, then simulate, reconstruct and analyze |
| Execution | Leaves commands to the agent; relies on MCP servers for data | One wrapper (`epic-run`); every container call goes through it |
| Versions | Not pinned | Image tag pinned per workspace and recorded in `config.json` |
| Verification | None stated | Commands verified against the pinned image (`reference/`) |
| Approval gates | Not specified | Init gate, plan approval, approval for downloads over 1 GB |

**Possible reuse (not adopted):**
- `lambda-fit`'s acceptance checks are a good pattern for an `analyze` recipe.
- The `pr-review` and `geometry-validation` procedures could inform the plugin's developer workflows.

## New-user test (2026-12-18)

The plugin was tested as a new user would meet it. A fresh Claude Code (2.1.352) with a sandboxed home had only `eic-skills` 1.0.0 installed, from `main`. It ran on a Linux host with apptainer and cvmfs but no Docker. A subagent played a new physics user through the terminal, with the same rules as epic-helper's agent test. Each scenario ran once. Auto mode was on, so no command-approval prompts appeared.

**Install (verified, run).** The documented `claude plugin install eic/skills` fails with `Plugin "eic/skills" not found in any configured marketplace`. `claude plugin marketplace add eic/skills`, then `claude plugin install eic-skills@eic-skills`, works.

**Scenario 1: setup and a pi+ study. It worked in about 6 min, but the plugin played no part.** The requests were "Set up the ePIC software in this folder", then 10 pi+ at 5 GeV, theta 80–100°, with reconstruction and the momentum resolution. No eic-skills skill loaded, because none covers setup or simulation, and the base model did the rest:
- **Setup:** it read and ran the official installer, which took 1.7 min. It installed the `eic_xl:nightly` image without asking the user.
- **Hit upstream bug 1:** npsim through `./eic-shell -- '...'` failed with `Failed to locate plugin epic_FileLoader ... bad any_cast`. This is [`docs/BUG.md`](../docs/BUG.md) entry 1: the launcher drops the epic libraries from `LD_LIBRARY_PATH`. It affects every tag, and it is not the nightly geometry, which runs under plain `apptainer exec` (verified, run, 2026-12-18, 1 event). The session concluded that the nightly geometry was broken and sourced `/opt/detector/epic-26.12.0/bin/thisepic.sh`. That restored the libraries but ran nightly npsim and eicrecon against the 26.12.0 geometry, a version mix it did not flag.
- **Run:** it wrote `run_sim.sh` (npsim and eicrecon, seed 12345) and `momres.py`, which matches tracks to truth through the association branches. It reported σ(dp/p) = 0.40 ± 0.10 % from 9 of 10 tracks, which agrees with epic-helper's σ68 = 0.34 % on the same request.
- **Missing:** compared with epic-helper there was no plan to approve, no pinned tag and no run record. The output sat in a loose folder, with eicrecon's `calibrations/`, `fieldmaps/` and `gdml/` caches mixed in.

**Scenario 2: the plugin's own `lambda-fit` example prompt. It succeeded, but took 31.5 min and needed a restart.** `Skill(eic-skills:lambda-fit)` loaded, and then:
1. It stopped at once. The plugin configures no MCP servers for Claude Code: its `.cursor/`, `.codex/` and `.vscode/` configs run them through Docker, and there is no `.mcp.json`. The session explained this and did not fake a result.
2. Asked to fix it, the session wrote `.mcp.json` itself. It runs `uproot-mcp-server`, `xrootd-mcp-server` and `rucio-eic-mcp` from the cvmfs `eic_xl` image through `apptainer exec`, with the tutorial's public read-only rucio account. Then the user had to restart Claude Code, approve the servers and retype the request, which loses the conversation.
3. About 8 min went into trial and error with the `execute_kernel` sandbox limits (`sum`, `type` and `x.sum()` fail; `np.sum` works). The tutorial documents these limits (see `ai-mcp.md`), but the skill does not.
4. Validating the schema of 30 files took 281 s. Each 10-file `execute_kernel_dataset` batch ran for several minutes in the background; up to 4 jobs ran at once.
5. **Result:** 36,690 events and every one of the skill's acceptance checks passed. Λ: μ = 1.11640 ± 0.00045 GeV, σ = 3.55 ± 0.45 MeV, yield 105 ± 18, χ²/ndf 0.95. Λ̄: μ = 1.11530 ± 0.00025 GeV, σ = 2.00 ± 0.30 MeV, yield 97 ± 18, χ²/ndf 0.74. It gave the DID, the file list and the tool calls.

**Assessment:**
- **Value:** eic/skills adds value only where a skill is concrete. `lambda-fit` steered the procedure and its checks well, but a fresh install cannot run it without the servers, and on Docker-less clusters the shipped configs don't apply.
- **Generic skills:** the 7 other skills are checklists with no commands, and they had no effect on a user request.
- **What epic-helper should take from this:**
  - *Its advantages show up mostly around the run:* the pinned tag, the bug-1 workaround in `epic-run` (without it, the base model misread the failure and mixed versions), the plan gate, and the run record. The base model alone produces a correct gun-study number.
  - *An MCP route for remote data would need the setup handled for the user:* the apptainer `.mcp.json` above, the restart warning, and the sandbox rules.

