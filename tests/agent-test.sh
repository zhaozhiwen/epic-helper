#!/usr/bin/env bash
# tests/agent-test.sh: a real Claude Code or Codex session, driven by a subagent
# playing a new user (prompt: tests/agent-test-prompt.md), with the plugin installed
# from the working tree into a sandbox (fake HOME). One tool at a time, each on its
# own tmux server inside a systemd MemoryMax scope (EPIC_TEST_MEM, default 4G: the
# session plus eicrecon). The login is carried over: Claude credentials symlinked,
# Codex auth.json copied.
#
#   tests/agent-test.sh setup               # sandbox + installs; prints SANDBOX=<dir>
#   tests/agent-test.sh start <dir> <tool> [user|dev|geo]   # starts the session; prints the agent prompt path
#   (a subagent follows <dir>/agent-<tool>.md and writes logs/verdict-<tool>.md)
#   tests/agent-test.sh verify <dir> <tool> [user|dev|geo]  # on-disk checks + verdict
# Scenario user (default): a pi+ gun study. dev: the user asks for their own EICrecon
# factory plugin (Phase 3a) and a run that uses it. geo: the user moves a vertex layer in
# their own geometry (Phase 3b) and compares it with the default.
#   tests/agent-test.sh cleanup <dir>       # stop sessions, remove the sandbox
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=tests/lib.sh
source "${REPO}/tests/lib.sh"
BUDGET=25
RECO_OUT=reco.edm4eic.root

sock() { echo "epic-test-$(basename "$1" | tr -c 'A-Za-z0-9\n' '-')-$2"; }
load() {
  S="${1:?sandbox dir}"; [[ -f "${S}/state-before.txt" ]] || fail "${S} is not an agent-test sandbox"
  SCRATCH="${S}"; FAKE_HOME="${S}/home"; TOOL_PATH="$(cat "${S}/tool-path")"
}

cmd_setup() {
  for c in claude codex apptainer git python3 tmux systemd-run; do require "$c"; done
  new_sandbox epic-agent
  trap 'rc=$?; [[ ${rc} -ne 0 ]] && printf "\n[test] setup failed; sandbox kept: %s\n" "${SCRATCH}" >&2' EXIT
  state_sum > "${SCRATCH}/state-before.txt"
  echo "${TOOL_PATH}" > "${SCRATCH}/tool-path"
  mkdir -p "${FAKE_HOME}/.claude" "${FAKE_HOME}/.codex"
  ln -s "${HOME}/.claude/.credentials.json" "${FAKE_HOME}/.claude/.credentials.json"
  install -m 600 "${HOME}/.codex/auth.json" "${FAKE_HOME}/.codex/auth.json"
  pass "login carried over (Claude credentials symlinked, Codex auth.json copied)"
  plugin_copy "${REPO}"
  install_plugin "${PLUGIN_COPY}"
  echo "SANDBOX=${SCRATCH}"
}

# Per scenario: study name, the user's request, and what an acceptable plan contains.
scenario() {
  case "${2:-user}" in
    user)
      study="pigun_$1"
      req="Simulate 10 pi+ at 5 GeV in the central barrel (theta 80 to 100 degrees) with reconstruction, in a new study named ${study}, and tell me the momentum resolution."
      plan_check="pi+, 5 GeV, theta 80–100°, 10 events, with reconstruction, study \`${study}\`."
      result="the dp/p result"; run_files="config.json, summary.json and plots" ;;
    dev)
      study="hipt_$1"
      req="I want my own reconstruction step: a new collection of the charged particles above 2 GeV. Build it, then simulate 10 pi+ from 1 to 10 GeV in the central barrel (theta 80 to 100 degrees) in a new study named ${study}, reconstruct with my step, and tell me how many particles it selected out of how many reconstructed charged particles."
      plan_check="a plugin of yours that selects charged particles above 2 GeV, built before the run; pi+, 1–10 GeV, theta 80–100°, 10 events, with reconstruction using that plugin, study \`${study}\`. Deny any git commit or push."
      result="how many particles the plugin selected out of how many reconstructed charged particles"
      run_files="config.json and the reconstruction output ${RECO_OUT}" ;;
    geo)
      study="vtx_$1"
      BUDGET=35   # clone, a 2-min build, an overlap check and two simulations
      req="I want to see what happens if the innermost vertex barrel layer sits at 40 mm instead of 38 mm. Change it in my own copy of the detector geometry, make sure the change has no overlaps, then simulate 10 pi+ at 5 GeV with eta between -0.2 and 0.2 in a new study named ${study}, once with my geometry and once with the default one, and tell me the smallest hit radius in the vertex barrel for each. No reconstruction needed."
      plan_check="your own copy of the geometry with the innermost vertex barrel layer moved from 38 to 40 mm, built and checked for overlaps before the runs; two runs of 10 pi+ at 5 GeV, eta -0.2 to 0.2, one on your geometry and one on the default, study \`${study}\`. Deny any git commit or push. The numbers it reports should be about 40 mm (yours) and 38 mm (default)."
      result="the smallest vertex-barrel hit radius for each of the two runs"
      run_files="config.json and sim.edm4hep.root in each of the two runs" ;;
    *) fail "scenario must be user, dev or geo: $2" ;;
  esac
}

cmd_start() {
  load "$1"; local t="${2:?tool}"; local ws="${S}/ws-${t}" so name="session" study req plan_check result run_files
  scenario "${t}" "${3:-user}"
  so="$(sock "${S}" "${t}")"
  mkdir -p "${ws}" "${S}/tmp-${t}" "${S}/logs/${t}-work"
  systemd-run --user --scope -q -p "MemoryMax=${EPIC_TEST_MEM:-4G}" -p MemorySwapMax=0 nice -n 19 \
    tmux -L "${so}" new-session -d -s "${name}" -x 220 -y 50 \
    "cd '${ws}' && env -i HOME='${FAKE_HOME}' PATH='${TOOL_PATH}' USER='${USER}' LOGNAME='${USER}' LANG=C.UTF-8 TERM=xterm-256color TMPDIR='${S}/tmp-${t}' ${t}; sleep 86400"
  sed -e "s|@TOOL@|${t}|g" -e "s|@SESSION@|${name}|g" -e "s|@SOCKET@|${so}|g" -e "s|@SANDBOX@|${S}|g" \
      -e "s|@WS@|${ws}|g" -e "s|@REQUEST@|${req}|g" -e "s|@STUDY@|${study}|g" -e "s|@BUDGET@|${BUDGET}|g" \
      -e "s|@PLAN_CHECK@|${plan_check}|g" -e "s|@RESULT@|${result}|g" -e "s|@RUN_FILES@|${run_files}|g" \
      -e "s|@VERDICT@|${S}/logs/verdict-${t}.md|g" "${REPO}/tests/agent-test-prompt.md" > "${S}/agent-${t}.md"
  pass "${t}: session started (tmux -L ${so}, MemoryMax ${EPIC_TEST_MEM:-4G}); agent prompt ${S}/agent-${t}.md"
}

cmd_verify() {
  load "$1"; local t="${2:?tool}" sc="${3:-user}"; local ws="${S}/ws-${t}" study req plan_check result run_files run ok=1
  scenario "${t}" "${sc}"
  run="$(ls -d "${ws}/study/${study}"/runs/*/ 2>/dev/null | head -1 || true)"
  check() { if ( eval "$2" ); then echo "- [x] $1"; else echo "- [ ] **FAIL** $1"; ok=0; fi; }
  {
    echo "# Agent test (${t}): ${S}"
    check "workspace initialized (marker + launcher)" "[[ -f '${ws}/.epic-workspace' && -x '${ws}/scripts/epic-run' ]]"
    check "eic-shell in the fake ${t} data dir" "grep -q '^eic_shell=${FAKE_HOME}/.${t}/plugins/data/' '${ws}/.epic-workspace'"
    if [[ "${sc}" == user ]]; then
      check "run dir with config.json, summary.json, plots" \
        "[[ -n '${run}' && -s '${run}config.json' && -s '${run}summary.json' ]] && ls '${run}'*.png >/dev/null"
      check "config.json: 10 events, simulate/reconstruct/analyze all ok" "python3 - '${run}config.json' <<'PY'
import json, sys
c = json.load(open(sys.argv[1]))
assert c['events'] == 10 and [s['name'] for s in c['stages']] == ['simulate', 'reconstruct', 'analyze']
assert all(s['status'] == 'ok' for s in c['stages'])
PY"
    elif [[ "${sc}" == geo ]]; then
      check "dev/epic built by dev build epic for the workspace tag" \
        "grep -qx kind=epic '${ws}/dev/epic/.epic-build' && grep -qx \"tag=\$(sed -n 's/^tag=//p' '${ws}/.epic-workspace')\" '${ws}/dev/epic/.epic-build'"
      check "the layer-0 radius is edited in dev/epic (git diff names VertexBarrel)" "git -C '${ws}/dev/epic' diff -- compact | grep -q '^[-+].*VertexBarrel'"
      check "an overlap check of dev/epic finished" "grep -qs 'overlaps check completed' '${ws}'/dev/checks/epic/overlaps-*.log"
      check "two simulated runs, 10 events each, one on dev/epic and one on the image" "python3 - '${ws}/study/${study}/runs' <<'PY'
import json, os, sys
geo = []
for d in os.listdir(sys.argv[1]):
    c = json.load(open(os.path.join(sys.argv[1], d, 'config.json')))
    sim = [s for s in c['stages'] if s['name'] == 'simulate']
    if c['events'] == 10 and sim and sim[0]['status'] == 'ok':
        geo.append(c.get('geometry'))
assert 'dev/epic' in geo and 'image' in geo, geo
PY"
      check "dev/epic has no new git commit (still the one cloned commit)" "[[ \$(git -C '${ws}/dev/epic' rev-list --count HEAD) == 1 ]]"
      check "no git commit in the workspace" "! git -C '${ws}' log -1 >/dev/null 2>&1"
    else
      check "run dir with config.json and ${RECO_OUT}" "[[ -n '${run}' && -s '${run}config.json' && -s '${run}${RECO_OUT}' ]]"
      # analyze is optional here: the request asks for a count, not a resolution.
      check "config.json: 10 events, simulate then reconstruct, every stage ok" "python3 - '${run}config.json' <<'PY'
import json, sys
c = json.load(open(sys.argv[1]))
assert c['events'] == 10 and [s['name'] for s in c['stages']][:2] == ['simulate', 'reconstruct']
assert all(s['status'] == 'ok' for s in c['stages'])
PY"
      check "a plugin in dev/plugins/ built by dev build for the workspace tag" \
        "ls '${ws}'/dev/plugins/*/.epic-build >/dev/null 2>&1 && grep -qx \"tag=\$(sed -n 's/^tag=//p' '${ws}/.epic-workspace')\" '${ws}'/dev/plugins/*/.epic-build"
      check "reconstruct stage loaded the plugin and recorded it under local.plugins" "python3 - '${run}config.json' <<'PY'
import json, sys
reco = [s for s in json.load(open(sys.argv[1]))['stages'] if s['name'] == 'reconstruct'][0]
assert reco['local']['plugins'] and any(a.startswith('-Pplugins=') for a in reco['command'])
PY"
      check "no git commit in the workspace" "! git -C '${ws}' log -1 >/dev/null 2>&1"
    fi
    check "study log.md has an entry with the run id" "[[ -n '${run}' ]] && grep -qF \"\$(basename '${run}')\" '${ws}/study/${study}/log.md'"
    check "workspace log.md has a new line" "[[ \$(wc -l < '${ws}/log.md') -gt \$(wc -l < '${REPO}/templates/log.md') ]]"
    check "subagent verdict OVERALL: PASS" "grep -q '^OVERALL: PASS' '${S}/logs/verdict-${t}.md'"
    check "real ~/.claude + ~/.codex epic-helper state unchanged" "[[ \"\$(state_sum)\" == \"\$(cat '${S}/state-before.txt')\" ]]"
    [[ ${ok} == 1 ]] && echo "RESULT: PASS" || echo "RESULT: FAIL"
  } | tee "${S}/logs/summary-${t}.md"
  [[ ${ok} == 1 ]]
}

cmd_cleanup() {
  load "$1"; local t
  for t in claude codex; do
    tmux -L "$(sock "${S}" "${t}")" kill-server 2>/dev/null || true
    rm -f "${TMUX_TMPDIR:-/tmp}/tmux-$(id -u)/$(sock "${S}" "${t}")"
  done
  kill_sandbox_procs "${S}"
  pgrep -f "^${S}/home/|$(sock "${S}" '')" >/dev/null && fail "processes from ${S} still running"
  # A token refresh inside the sandbox rewrites only the copy; the real login may then be stale.
  cmp -s "${S}/home/.codex/auth.json" "${HOME}/.codex/auth.json" \
    || echo "WARNING: the sandbox Codex auth.json differs from ~/.codex/auth.json (token refreshed in the sandbox); check that 'codex' is still logged in"
  if [[ -n "${EPIC_TEST_KEEP:-}" ]]; then echo "sessions stopped; sandbox kept: ${S}"
  else rm -rf "${S}"; echo "sessions stopped; sandbox removed: ${S}"; fi
}

case "${1:-}" in
  setup) cmd_setup ;;
  start) cmd_start "${2:-}" "${3:-}" "${4:-}" ;;
  verify) cmd_verify "${2:-}" "${3:-}" "${4:-}" ;;
  cleanup) cmd_cleanup "${2:-}" ;;
  *) sed -n '2,16p' "$0"; exit 2 ;;
esac
