# Design

## Problem

The ePIC stack (DD4hep, Geant4 through npsim, EICrecon, ROOT and podio) ships as one container image, `eic_xl`, launched by `eic-shell`. New users run into three problems:
- installing eic-shell (and dealing with cvmfs, apptainer and Docker);
- knowing which tag they are on (the installer defaults to nightly);
- tutorials that have drifted out of date as the stack moves each month.

## Architecture

```
skills/epic/ (natural language) --> scripts/epic-run --> eic-shell -- <cmd> --> eic_xl:<tag>
                                      |                                      (cvmfs or local image)
                                      +-- .epic-workspace (tag, eic_shell)
```

- **One skill and one wrapper.** The workflow has too many parameters for flag-heavy slash commands, and Codex has no slash commands. So the plugin has none.
- **Wrap `eic-shell`, don't replace it.** The official launcher already handles binds, the environment (`/etc/eic-env.sh`) and Docker versus apptainer. The wrapper adds pinning, workspace bookkeeping and the approval gates.
- **Pin per workspace.** This makes results reproducible, and moving to a new tag becomes a deliberate step.
- **Dated, verified reference digests** in place of answering from memory. A command reaches the skill only after it has been checked against the pinned image.
