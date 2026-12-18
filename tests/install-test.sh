#!/usr/bin/env bash
# tests/install-test.sh: install the working tree into a clean Claude Code and
# Codex (fake HOME, whitelisted env), then drive the installed plugin the way the
# skill does, without a model. Needs claude, codex, apptainer, cvmfs, git and network
# (the official installer is downloaded; with cvmfs it only makes symlinks).
# Heavy steps: smoke for each tool, one real 1-event simulate --reconstruct +
# analyze for Claude Code only, under a systemd MemoryMax scope (EPIC_TEST_MEM, 3G).
# EPIC_TEST_KEEP=1 keeps the sandbox. Takes about 2 minutes.
# --from-github: install with the README's commands from the published repository
# instead, and compare the installed tree with a fresh clone of its main branch.
set -euo pipefail
FROM_GITHUB=0; [[ "${1:-}" == "--from-github" ]] && FROM_GITHUB=1

REPO="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=tests/lib.sh
source "${REPO}/tests/lib.sh"
for c in claude codex apptainer git python3; do require "$c"; done
CVMFS_TAG="$(sed -n 's/^EIC_TAG="\(.*\)"/\1/p' "${REPO}/scripts/epic-run")"
[[ -d "/cvmfs/singularity.opensciencegrid.org/eicweb/eic_xl:${CVMFS_TAG}" ]] \
  || fail "needs cvmfs with eic_xl:${CVMFS_TAG} (otherwise init would pull and build the image: 5 GB download, 30 min)"
CAP=(nice -n 19)
systemd-run --user --scope -q true 2>/dev/null \
  && CAP=(systemd-run --user --scope -q -p "MemoryMax=${EPIC_TEST_MEM:-3G}" -p MemorySwapMax=0 nice -n 19)

new_sandbox epic-install
STATE_BEFORE="$(state_sum)"
DATA=epic-helper-epic-helper

if (( FROM_GITHUB )); then
  URL="https://github.com/$(sed -n 's/^FEEDBACK_REPO="\(.*\)"/\1/p' "${REPO}/scripts/epic-run")"
  log "setup: clean Claude Code + Codex, plugin from ${URL}"
  git clone -q --depth 1 "${URL}" "${SCRATCH}/clone" || fail "cannot clone ${URL}"
  plugin_copy "${SCRATCH}/clone"
  install_plugin "${URL}"
else
  log "setup: clean Claude Code + Codex, plugin from the working tree"
  plugin_copy "${REPO}"
  install_plugin "${PLUGIN_COPY}"
fi

for t in claude codex; do
  W="${WRAPPER[$t]}"; ROOT="$(dirname "$(dirname "${W}")")"; v="${VAR[$t]}"
  ws="${SCRATCH}/ws-${t}"; L="${ws}/scripts/epic-run"; mkdir -p "${ws}"
  log "${t}: installed tree ${ROOT#"${FAKE_HOME}"/}"

  for f in .claude-plugin/plugin.json skills/epic/SKILL.md templates/workspace-launcher.sh \
           templates/study/AGENTS.md reference/README.md scripts/epic_stage.py; do
    [[ -s "${ROOT}/${f}" ]] || fail "${t}: installed tree lacks ${f}"
  done
  n="$(find "${ROOT}" -type f -not -path '*/.git/*' | wc -l)"   # Codex keeps .git/ from a git source
  [[ "${n}" == "${COPY_FILES}" ]] || fail "${t}: installed tree has ${n} files, the copy ${COPY_FILES} (nested or missing files)"
  pass "${t}: installed tree complete (${n} files, no nested copy)"

  ( cd "${ws}" && iso "${v}" "${W}" init ) > "${SCRATCH}/logs/init-${t}.log" 2>&1 \
    || fail "${t}: init failed; see ${SCRATCH}/logs/init-${t}.log"
  for f in .epic-workspace AGENTS.md CLAUDE.md README.md .gitignore log.md result.md; do
    [[ -f "${ws}/${f}" ]] || fail "${t}: init did not write ${f}"
  done
  [[ -x "${L}" && -d "${ws}/study" ]] || fail "${t}: init wrote no launcher or study/"
  sh="$(sed -n 's/^eic_shell=//p' "${ws}/.epic-workspace")"
  [[ "${sh}" == "${FAKE_HOME}/.${t}/plugins/data/${DATA}/eic-shell/${CVMFS_TAG}/eic-shell" && -x "${sh}" ]] \
    || fail "${t}: eic-shell not installed in the fake ${t} data dir: ${sh}"
  grep -qx "tag=${CVMFS_TAG}" "${ws}/.epic-workspace" || fail "${t}: marker tag is not ${CVMFS_TAG}"
  grep -q "Container deployment successful\|eic-shell" "$(dirname "${sh}")/install.log" 2>/dev/null \
    || fail "${t}: no installer log at $(dirname "${sh}")/install.log"
  pass "${t}: init installed eic-shell into the ${t} data dir and wrote the workspace"

  out="$( cd "${ws}/study" && iso "${v}" "${L}" info )"
  grep -qxF "plugin:         ${ROOT}" <<<"${out}" || fail "${t}: launcher did not run the ${t} install: ${out}"
  grep -qxF "version:        $(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "${REPO}/.claude-plugin/plugin.json")" <<<"${out}" \
    || fail "${t}: info reports the wrong version: ${out}"
  out="$( cd "${ws}" && iso "${L}" paths )"
  grep -qxF "workspace:  $(cd "${ws}" && pwd -P)" <<<"${out}" || fail "${t}: plain-terminal paths: ${out}"
  pass "${t}: launcher runs the ${t} install from a subfolder; plain terminal works"

  ( cd "${ws}" && iso "${v}" "${L}" init ) > "${SCRATCH}/logs/reinit-${t}.log" 2>&1 \
    && grep -q 'keeping this workspace' "${SCRATCH}/logs/reinit-${t}.log" \
    || fail "${t}: re-init did not keep the workspace eic-shell; see logs/reinit-${t}.log"
  pass "${t}: re-init is idempotent"

  out="$( cd "${ws}" && iso "${v}" EPIC_RUN_DRYRUN=1 "${L}" simulate drytest --gun pi+ --momentum 5 --theta 80:100 --events 1 )"
  grep -q '"npsim", "--compactFile", "$DETECTOR_PATH/epic_craterlake.xml"' <<<"${out}" \
    || fail "${t}: dry-run simulate: ${out}"
  [[ ! -e "${ws}/study/drytest" ]] || fail "${t}: dry run created study/drytest"
  pass "${t}: dry-run simulate through the installed stage script"

  ( cd "${ws}" && "${CAP[@]}" "${ISO[@]}" "${v}" "${L}" smoke ) > "${SCRATCH}/logs/smoke-${t}.log" 2>&1 \
    && grep -q 'smoke: PASS' "${SCRATCH}/logs/smoke-${t}.log" \
    || fail "${t}: smoke failed; see ${SCRATCH}/logs/smoke-${t}.log"
  pass "${t}: smoke PASS in the container"
done

log "claude: real 1-event chain through the installed plugin"
ws="${SCRATCH}/ws-claude"; L="${ws}/scripts/epic-run"
( cd "${ws}" && "${CAP[@]}" "${ISO[@]}" CLAUDECODE=1 "${L}" simulate chain --gun pi+ --momentum 5 \
    --theta 80:100 --events 1 --seed 1 --reconstruct ) > "${SCRATCH}/logs/chain.log" 2>&1 \
  || fail "simulate --reconstruct failed; see ${SCRATCH}/logs/chain.log"
d="$(sed -n 's/^run dir: //p' "${SCRATCH}/logs/chain.log")"
[[ -n "${d}" ]] || fail "simulate printed no run dir"
( cd "${ws}" && "${CAP[@]}" "${ISO[@]}" CLAUDECODE=1 "${L}" analyze "${d}" ) >> "${SCRATCH}/logs/chain.log" 2>&1 \
  || fail "analyze failed; see ${SCRATCH}/logs/chain.log"
python3 - "${d}/config.json" "${REPO}/.claude-plugin/plugin.json" <<'PY' || fail "config.json content; see ${d}/config.json"
import json, sys
c = json.load(open(sys.argv[1])); v = json.load(open(sys.argv[2]))["version"]
assert c["plugin_version"] == v, c["plugin_version"]
assert [s["name"] for s in c["stages"]] == ["simulate", "reconstruct", "analyze"]
assert all(s["status"] == "ok" for s in c["stages"])
PY
for f in sim.edm4hep.root reco.edm4eic.root summary.json gen_p.png; do
  [[ -s "${d}/${f}" ]] || fail "run dir lacks ${f}"
done
[[ -f "${ws}/study/chain/AGENTS.md" ]] || fail "study not seeded from the installed templates"
pass "claude: simulate --reconstruct + analyze; config.json records plugin version and 3 ok stages"

log "isolation"
[[ "$(state_sum)" == "${STATE_BEFORE}" ]] || fail "the real ~/.claude or ~/.codex epic-helper state changed"
pass "real ~/.claude and ~/.codex epic-helper state unchanged"

echo; echo "install-test: ${N_PASS} passed, ${SECONDS}s"
