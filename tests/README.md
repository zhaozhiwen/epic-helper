# Tests

- **`tests/quick-test.sh`** needs no container and takes a few seconds. It covers:
  - skill frontmatter lint, `bash -n`, the JSON manifests and the `CLAUDE.md` mirrors;
  - checking that the tag is pinned in exactly one place;
  - the host subcommands;
  - `init` and `exec` against a stub eic-shell (idempotent re-init, argv passed through verbatim, unsafe tag rejected).
- **`tests/quick-test.sh --container`** runs everything above, then a real `init` (with the dev eic-shell below), `smoke`, `exec` and `shell` in a temp workspace. It needs cvmfs and apptainer.

- **`tests/dev-eic-shell.sh`** prints the repo's dev eic-shell, `templates/eic-shell/<tag>/eic-shell` (gitignored). It installs it first if missing, using the official installer with cvmfs only. `--container` and the chain test reuse it through `init --eic-shell`, so tests never write into the real plugin data dir.
- **`tests/chain-test.sh`** (about 4 minutes) runs a real `simulate --reconstruct` and `analyze` on 1 pi+ event in a temp workspace, then two generated Pythia 8 DIS runs (2 events each, seeds 31 and 32) and checks they differ in beam effects.
  - It checks the stage status, `summary.json`, the PNG output, the `config.json` contents, and that a second `reconstruct` is refused.
  - It needs about 3 GB of memory and runs under a systemd `MemoryMax` scope (`EPIC_TEST_MEM`, default `3G`) when one is available, as do the chain tests below.
- **`tests/dev-chain-test.sh`** (about 2 minutes) builds a processor and a factory plugin with `dev build`, runs `simulate --reconstruct --plugins ... --set ... --keep ...` on 4 events, and checks that the factory selected exactly the particles above the `--set` cut, that `--keep` kept the default output, that `hists.root` was filled, that `config.json` records the plugins, and that an edited plugin is refused.
- **`tests/geo-chain-test.sh`** (about 6 minutes, network for the clone) runs `dev get epic`, `dev build epic`, `dev overlaps` and `dev display` on `epic_vertex_only`, then `simulate --reconstruct --dev epic`. It checks that `config.json` and both logs name `dev/epic/install`, moves vertex barrel layer 0 from 38 to 40 mm and checks that the hits follow while a run without `--dev` stays at 38 mm, and that an edited geometry is refused by `simulate` and by `reconstruct` of a run simulated before the edit.
- **`tests/reco-chain-test.sh`** (about 16 minutes, network; run on request) runs `dev get eicrecon` and `dev build eicrecon`, then `simulate --reconstruct --dev eicrecon`. It checks that every plugin in `reconstruct.log` loads from `dev/EICrecon/install` and that `config.json` records `local.eicrecon`. It then adds a marker line to eicrecon's `main()` and checks that `reconstruct --dev eicrecon` refuses the stale build, that the rebuilt eicrecon prints the marker, and that a run without `--dev` uses the image's EICrecon.

- **`tests/install-test.sh`** installs the working tree into a clean Claude Code and Codex, in a sandbox under `/var/tmp` with a fake `HOME` and `env -i`. No model is called.
  - **Installed tree, for each tool:** it must be complete, with no nested copy through the `plugins/epic-helper` symlink.
  - **Workspace:** `init` must install eic-shell into that tool's data dir. The launcher must run that tool's install from a subfolder, and a re-init must keep the workspace.
  - **Container:** a dry-run `simulate` must work, and `smoke` must pass in the container.
  - **Claude Code only:** one real 1-event `simulate --reconstruct` and `analyze`.
  - **At the end:** your real `~/.claude` and `~/.codex` epic-helper state must be unchanged.
  - It needs cvmfs and network access, because it downloads the official installer. It takes about 2 minutes; `EPIC_TEST_KEEP=1` keeps the sandbox.
  - **`--from-github`** installs from the published repository with the README's commands instead, and compares the installed tree with a fresh clone of `main`. Codex keeps a `.git/` folder in that install; it is not counted.

- **`tests/agent-test.sh`** runs one real Claude Code or Codex session in the same kind of sandbox, driven by a subagent that plays a new user. The subagent's brief is `tests/agent-test-prompt.md`.
  - **Flow:** `setup` → `start <dir> <tool> [scenario]` → the subagent follows `<dir>/agent-<tool>.md` → `verify <dir> <tool> [scenario]` → `cleanup <dir>`.
  - **Requests:** a setup request, then the scenario's study:
    - `user` (default): a 10-event pi+ run with reconstruction and a dp/p answer;
    - `dev`: the user's own EICrecon plugin selecting charged particles above 2 GeV, built, then used in a 10-event run;
    - `geo`: the innermost vertex barrel layer moved from 38 to 40 mm in the user's own geometry, an overlap check, and 10 pi+ on both geometries.
  - **Verify checks:** the marker, the eic-shell in the tool's data dir, the scenario's builds and runs and their `config.json`, the log entries, the subagent's verdict, and the isolation guard.
  - **Resources:** each session runs on its own tmux server inside a systemd scope with `MemoryMax` (`EPIC_TEST_MEM`, default `4G`, which covers the session plus eicrecon). Run the tools one after the other.
  - **Login:** your login is carried over. Claude credentials are symlinked and Codex `auth.json` is copied. It costs model calls; about 15 to 25 minutes per tool.

## Not covered yet

- The macOS/Docker install path.
- The no-cvmfs install path has no automated test: it pulls 5 GB and takes 30 minutes. It was checked once by hand on 2026-12-18 (a Claude Code session on a host without cvmfs, setup and a 10-event study, PASS); `quick-test.sh` covers its refusal text and the `doctor` space checks.
