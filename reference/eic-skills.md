# eic/skills repository: comparison digest

- **Source:** https://github.com/eic/skills (README, layout, all 8 skill files, `.claude-plugin/plugin.json`, LICENSE). The newest commit is dated 2026-11-10 (PR #10); 15 commits on `main`.
- **Read:** 2026-12-17
- **Purpose of this digest:** to know what the community effort covers, where it overlaps with epic-helper, and what can be reused. It is not instructions for this plugin.

## What it is

- A shared repository of tool-agnostic agent and skill definitions for the EIC community. It packages them for Copilot CLI, Claude Code (`.claude-plugin/`), Codex (`.codex-plugin/`) and Cursor.
- **Skills are YAML** (`apiVersion: eic.ai/v1`, `kind: Skill`, all at version 1.0.0), not `SKILL.md` files.
  - `skills/core/`: `issue-triage`, `pr-review`, `release-notes`.
  - `skills/eic/`: `geometry-validation`, `lambda-fit`, `plotting-and-qa`, `recon-log-investigation`, `simulation-config-audit`.
- **Inconsistencies seen:**
  - `.claude-plugin/plugin.json` says MIT, but `LICENSE` is Apache-2.0.
  - The manifest points at `./copilot-plugin/skills/`, while the YAML skills are in `skills/`. The copilot folder was not read.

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
