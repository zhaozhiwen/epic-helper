# ePIC workspace

This folder is an ePIC software workspace set up by the `epic-helper` plugin.

- To work here, ask the agent in plain language, for example: "simulate 10 pi+ at 5 GeV in the barrel".
- `scripts/epic-run info` shows which ePIC image tag this workspace is pinned to.
- To enter the container yourself, run `scripts/epic-run shell`.
- Each study lives in `study/<name>/`, and its history is in that folder's `log.md`.
