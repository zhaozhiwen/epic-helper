#!/usr/bin/env bash
# Print the path of the repo's dev eic-shell, templates/eic-shell/<pinned tag>/eic-shell
# (gitignored, never shipped), installing it first with the official installer if missing.
# Container tests reuse it read-only via `init --eic-shell`, so developing the plugin
# never writes into the real ~/.claude or ~/.codex plugin data dir.
# cvmfs only: the installer then just links the image (no download).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TAG="$(sed -n 's/^EIC_TAG="\(.*\)"/\1/p' "${ROOT}/scripts/epic-run")"
DIR="${ROOT}/templates/eic-shell"; PREFIX="${DIR}/${TAG}"
IMAGE="/cvmfs/singularity.opensciencegrid.org/eicweb/eic_xl:${TAG}"

if [[ ! -x "${PREFIX}/eic-shell" ]]; then
  [[ -d "${IMAGE}" ]] || { echo "dev-eic-shell: ${IMAGE} not on cvmfs; refusing a full image download" >&2; exit 1; }
  mkdir -p "${PREFIX}"
  curl -fsSL -o "${DIR}/install.sh" https://get.epic-eic.org
  (cd "${PREFIX}" && bash "${DIR}/install.sh" -p "${PREFIX}" -c eic_xl -v "${TAG}") >&2
  [[ -x "${PREFIX}/eic-shell" ]] || { echo "dev-eic-shell: installer left no ${PREFIX}/eic-shell" >&2; exit 1; }
fi
echo "${PREFIX}/eic-shell"
