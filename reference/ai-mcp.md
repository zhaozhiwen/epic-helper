# AI assistants and EIC MCP servers: digest

- **Source:** https://eic.github.io/tutorial-mcp/, episodes 01 to 06, all dated 2026-11-10
- **Read:** 2026-12-17
- **Checked against:** `eic_xl:26.12.0-stable` through `epic-run exec`. Only the read-only `eic-mcp` subcommands were run; no server was started.

## What ships in the image

- **verified (on disk):** `/opt/local/bin` has `eic-mcp` (the launcher), the server binaries, and three assistant clients: `opencode`, `claude` and `copilot`. `codex` is **not** in the image.
- **verified (run):** `eic-mcp list` shows these servers:

  | name | port | transport | enabled by default | repository |
  |---|---|---|---|---|
  | uproot | 9101 | http | yes | github.com/eic/uproot-mcp-server |
  | xrootd | 9102 | http | yes | github.com/eic/xrootd-mcp-server |
  | rucio | 9103 | http | yes | github.com/eic/rucio-eic-mcp-server |
  | zenodo | 9104 | stdio only | no | github.com/eic/zenodo-mcp-server |

- **What the servers do (tutorial):**
  - **rucio** finds datasets and their files and gives `root://` replica URLs (tools `list_dids`, `list_files`, `list_file_replicas`).
  - **xrootd** browses the data store and checks that files exist.
  - **uproot** reads a remote file in place and returns small summaries: schema, statistics, histograms and short NumPy kernels (tools `validate_dataset_schema`, `execute_kernel`, `execute_kernel_dataset`, `get_tree_info`).
  - **zenodo** searches Zenodo, including ePIC documents.
- **Credentials:** none needed. rucio uses the shared read-only `eicread` account (see `file-access.md`).

## How it runs

- **verified (help text):** the servers run inside eic-shell and listen at `http://127.0.0.1:910x/mcp`.
  - **The servers have no authentication.** `EIC_MCP_HOST=0.0.0.0 eic-mcp up` exposes them to other machines.
  - On a shared node, the tutorial warns that the ports are open to every user. There, skip `eic-mcp up` and let the client start its own servers.
- **Commands (help text):** `eic-mcp up`, `eic-mcp status`, `eic-mcp logs NAME`, `eic-mcp down`, `eic-mcp restart`.
- **Client config:** `eic-mcp config CLIENT` **writes** that client's config file in the current directory. `eic-mcp config CLIENT -` only prints it.
- **verified (run):** `eic-mcp config claude -` prints a `.mcp.json`-style block, `{"mcpServers": {"uproot": {"type": "http", "url": "http://127.0.0.1:9101/mcp"}, ...}}`. `eic-mcp config codex -` prints TOML `[mcp_servers.uproot] url = "http://127.0.0.1:9101/mcp"`, and the same for xrootd and rucio.
- **The servers stop when the eic-shell that started them exits** (tutorial).
- **On macOS (Docker):** start eic-shell with `DOCKER_OPTIONS="$(./eic-shell -- eic-mcp docker-args)" ./eic-shell` (tutorial and help text).

## Use and limits (tutorial)

- **Example tasks:**
  - list the RECO campaigns;
  - find a campaign dataset and its file count;
  - print the `events` schema;
  - fit the Lambda0 mass over 30 campaign files, using the `lambda-fit` skill from github.com/eic/skills.
- **uproot sandbox rules:** no `import`, no tuple unpacking in `for` loops, `np.sum(x)` rather than `x.sum()`. Test a kernel on one file first, because the dataset tools hide errors. Never call `get_tree_info` on an EDM4eic file: it returns about 1.5 MB.
- **rucio:** keep `limit` at 50 or less.
- **Caveats:** treat every model output as a hypothesis, and smaller models may call different tools.
- **unverified:** the servers were not started or queried here. The data host the tutorial names is a BNL XRootD door, which differs from the JLab cache used in `file-access.md`.

## Relation to epic-helper

- epic-helper does not depend on these servers. Its own path to the same data (rucio CLI, xrootd, uproot through `epic-run exec`) is verified in `file-access.md` and `analysis.md`.
- **Using them is optional, and it changes the user's tool configuration.**
  - The agent must ask before running `eic-mcp config` in a user folder.
  - It must ask before starting servers on a shared machine, since they have no authentication.
