# epic-helper

`epic-helper` is a plugin for Claude Code and Codex CLI. It lets ePIC (EIC) physics users set up and run the ePIC software stack by asking in plain language. One skill (`epic`) drives one wrapper (`scripts/epic-run`), which runs everything through the official `eic-shell`, pinned to one stable image tag.

> **New to the ePIC software?** Start with the **[ePIC software guide](docs/epic-software-guide.md)**: what the stack is made of, how simulation, reconstruction and analysis fit together, and how to run or change each piece, with or without this plugin.

**Status: v0.0.1.** Setup, simulation, reconstruction, analysis and the developer workflows are checked against `eic_xl:26.12.0-stable`.

## Requirements

- Linux with apptainer or singularity, and ideally `/cvmfs`. Without it, setup pulls and builds the image on your machine: about 5 GB download, 30 minutes, 25 GB of temporary disk and 15 GB kept (the image plus apptainer's cache).
- bash and curl. Python 3 with PyYAML is needed only to run the tests.

## Install

Claude Code:

```
/plugin marketplace add https://github.com/zhaozhiwen/epic-helper
/plugin install epic-helper@epic-helper
```

Codex CLI:

```
codex plugin marketplace add https://github.com/zhaozhiwen/epic-helper
codex plugin add epic-helper@epic-helper
```

On Codex, allow it to ask before running commands outside its sandbox ([details](docs/usage.md#codex-permissions)).

## Use it: ask in plain language

Start the agent in an empty folder and ask. Setup runs when you ask for it; for anything else, the agent shows a plan and waits for your approval before it simulates, reconstructs or builds anything.

| You ask | It does |
|---|---|
| "Set up ePIC software here" | installs eic-shell pinned to `26.12.0-stable` and checks it |
| "Simulate 10 pi+ at 5 GeV in the barrel and tell me the momentum resolution" | npsim → eicrecon → summary and plots |
| "Run 10 DIS 10x100 events from the campaign HepMC3" | streams the campaign file through simulation and reconstruction |
| "Generate my own Pythia DIS events at 18x275" | Pythia 8 with EIC beam effects, then the same chain |
| "Add a collection of tracks above 2 GeV" | writes, builds and runs your own EICrecon plugin |
| "Move the first vertex layer to 40 mm and check overlaps" | builds your own copy of the geometry and compares it with the default |
| "Change this EICrecon algorithm and rerun" | builds your own copy of EICrecon and reconstructs with it |

Every run lands in `study/<name>/runs/<id>/`, with a `config.json` that records the image, detector, seed and exact commands, so it can be reproduced. To run the same commands yourself, see [docs/usage.md](docs/usage.md).

## Documentation

| File | What it covers |
|---|---|
| **[docs/epic-software-guide.md](docs/epic-software-guide.md)** | **Start here.** The ePIC software for users and developers: the pieces, versions, running a study, changing geometry, reconstruction or the data model. |
| [docs/usage.md](docs/usage.md) | The plugin manual: `epic-run` commands, run folders, developer workflows by hand, feedback, all known limitations. |
| [docs/BUG.md](docs/BUG.md) | Upstream bugs found in the ePIC software and docs, with workarounds. |
| [reference/](reference/README.md) | Digests of the official ePIC tutorials and docs, each linking its source and the date it was read, with every item marked as verified in the image, unverified or stale. The agent reads these; they are also a quick, checked summary for you. |
| [docs/DESIGN.md](docs/DESIGN.md) | Why the plugin is built this way. |
| [AGENTS.md](AGENTS.md), [tests/README.md](tests/README.md) | For contributors: rules and test tiers. |

## Known limitations

- Tested only on Linux with apptainer, with and without cvmfs. macOS (Docker) is untested.
- Each workspace stays on the stable tag it was set up with, because nightly results cannot be reproduced ([why and how to change it](docs/usage.md#why-a-pinned-stable-tag)).
- Full-detector simulation needs about 2.5 GB of memory.
- `simulate --generate` covers Pythia 8 neutral-current DIS only.

The full list is in [docs/usage.md](docs/usage.md#known-limitations). When the plugin gets in your way, the agent can draft a GitHub issue for you, sent only with your approval ([feedback](docs/usage.md#feedback)).

## License

MIT
