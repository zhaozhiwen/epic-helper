#!/usr/bin/env bash
# Quick test. Default: container-free (lints, syntax, host subcommands, init/exec
# against a stub eic-shell). --container: also real init + smoke in a temp workspace,
# reusing the repo's dev eic-shell (tests/dev-eic-shell.sh; needs cvmfs + apptainer).
# Never installs into the real plugin data dir.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RUN="${ROOT}/scripts/epic-run"
CONTAINER=0; [[ "${1:-}" == "--container" ]] && CONTAINER=1
pass=0; fail=0
ok()   { echo "[ok]   $*"; pass=$((pass + 1)); }
bad()  { echo "[FAIL] $*"; fail=$((fail + 1)); }
check() { local name="$1"; shift; if "$@" >/dev/null 2>&1; then ok "${name}"; else bad "${name}"; fi; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/epic-helper-test.XXXXXX")"
trap 'rm -rf "${TMP}"' EXIT

# --- static -------------------------------------------------------------------
check "skill frontmatter lint" python3 "${ROOT}/tests/lint-skill-frontmatter.py"
for f in "${ROOT}/tests/dev-eic-shell.sh" "${ROOT}/scripts/epic-run" "${ROOT}/templates/workspace-launcher.sh" "${ROOT}/tests/quick-test.sh" "${ROOT}/tests/chain-test.sh" "${ROOT}/tests/dev-chain-test.sh" "${ROOT}/tests/install-test.sh" "${ROOT}/tests/lib.sh" "${ROOT}/tests/agent-test.sh"; do
  check "bash -n ${f#"${ROOT}"/}" bash -n "${f}"
done
for f in "${ROOT}"/.claude-plugin/*.json "${ROOT}"/.codex-plugin/*.json "${ROOT}"/.agents/plugins/*.json; do
  check "json ${f#"${ROOT}"/}" python3 -m json.tool "${f}"
done
v1="$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["version"])' "${ROOT}/.claude-plugin/plugin.json")"
v2="$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["version"])' "${ROOT}/.codex-plugin/plugin.json")"
[[ "${v1}" == "${v2}" ]] && ok "manifest versions match (${v1})" || bad "manifest versions differ: ${v1} vs ${v2}"
mirror_ok=1
while IFS= read -r a; do
  c="$(dirname "${a}")/CLAUDE.md"
  [[ -f "${c}" && ! -L "${c}" && "$(cat "${c}")" == "@AGENTS.md" ]] || { mirror_ok=0; echo "       bad mirror: ${c}"; }
done < <(find "${ROOT}" -name AGENTS.md -not -path '*/.git/*' -not -path '*/plugins/*')
(( mirror_ok )) && ok "every CLAUDE.md is @AGENTS.md" || bad "CLAUDE.md mirror"
[[ "$(readlink "${ROOT}/plugins/epic-helper")" == ".." ]] && ok "plugins/epic-helper -> .." || bad "plugins/epic-helper symlink"
tag="$(sed -n 's/^EIC_TAG="\(.*\)"/\1/p' "${RUN}")"
grep -rqF "${tag}" "${ROOT}/skills" && bad "pinned tag ${tag} leaked into skills/" || ok "tag pinned only in scripts/epic-run"

# --- host subcommands ---------------------------------------------------------
check "help" "${RUN}" help
check "info" "${RUN}" info
check "paths" "${RUN}" paths
"${RUN}" doctor >/dev/null 2>&1; rc=$?
(( rc <= 1 )) && ok "doctor runs (exit ${rc})" || bad "doctor crashed (exit ${rc})"

# --- init/exec against a stub eic-shell ----------------------------------------
STUB="${TMP}/stub/eic-shell"; mkdir -p "$(dirname "${STUB}")"
cat > "${STUB}" <<'EOF'
#!/bin/bash
VERSION=26.01.0-stable
[ "$1" = "--" ] && shift
printf 'STUB:%s\n' "$@"
EOF
chmod +x "${STUB}"
WS="${TMP}/ws"; mkdir -p "${WS}"
( cd "${WS}" && "${RUN}" init --eic-shell "${STUB}" ) >/dev/null 2>&1 \
  && ok "init --eic-shell (stub)" || bad "init --eic-shell (stub)"
[[ "$(sed -n 's/^tag=//p' "${WS}/.epic-workspace")" == "26.01.0-stable" ]] \
  && ok "marker records the stub's tag" || bad "marker tag"
missing=""
for f in AGENTS.md CLAUDE.md README.md .gitignore log.md result.md scripts/epic-run; do
  [[ -e "${WS}/${f}" ]] || missing+=" ${f}"
done
[[ -z "${missing}" ]] && ok "init wrote workspace files" || bad "init did not write:${missing}"
echo "user edit" >> "${WS}/log.md"
( cd "${WS}" && "${RUN}" init ) >/dev/null 2>&1 && grep -q "user edit" "${WS}/log.md" \
  && ok "re-init keeps user files and the stub eic-shell" || bad "re-init clobbered or failed"
[[ "$(sed -n 's/^eic_shell=//p' "${WS}/.epic-workspace")" == "$(readlink -f "${STUB}")" ]] \
  && ok "re-init keeps the recorded eic-shell" || bad "re-init changed eic_shell"
mkdir -p "${WS}/study/a/runs/x"
out="$(cd "${WS}/study/a/runs/x" && "${RUN}" exec 'echo hi | cat' 2>&1)"
[[ "${out}" == STUB:*thisepic.sh*$'\n''echo hi | cat' ]] && ok "exec restores the detector env, then runs one string as given" || bad "exec single string: ${out}"
out="$(cd "${WS}" && "${RUN}" exec printf '%s|' 'a b' "c'd" 2>&1)"
[[ "${out}" == *$'\n'"printf %s\\| a\\ b c\\'d" ]] && ok "exec quotes multi-word argv" || bad "exec argv: ${out}"
( cd "${WS}" && "${RUN}" init --tag 'bad tag;rm' ) >/dev/null 2>&1 \
  && bad "init accepted an unsafe tag" || ok "init rejects an unsafe tag"

check "py_compile scripts/epic_stage.py" python3 -m py_compile "${ROOT}/scripts/epic_stage.py"
dry() { (cd "${WS}" && EPIC_RUN_DRYRUN=1 "${RUN}" simulate "$@" 2>&1); }
out="$(dry pigun --gun pi+ --momentum 1:10 --theta 3:45 --seed 7 --reconstruct)"
has_all() { local x; for x in "${@:2}"; do [[ "$1" == *"$x"* ]] || return 1; done; }
has_all "${out}" '"1.0*GeV"' '"45.0*deg"' '"cos(theta)"' '"--random.seed", "7"' '"-Pjana:nevents=10"' \
  && ok "dry-run gun argv (units, cos(theta), seed, eicrecon)" || bad "dry-run gun: ${out}"
out="$(dry dis --input 'root://h:8443//p/minQ2=1/f.hepmc3.tree.root' --config epic_craterlake_10x100 --skip 5)"
[[ "${out}" == *'"root://h:8443//p/minQ2=1/f.hepmc3.tree.root", "--skipNEvents", "5"'* && "${out}" == *'epic_craterlake_10x100.xml'* ]] \
  && ok "dry-run HepMC3 input keeps the root:// URL intact" || bad "dry-run input: ${out}"
out="$(dry pigun --gun pi+ --momentum 5 --eta=-1:1)"
[[ "${out}" == *'"--gun.etaMin", "-1.0", "--gun.etaMax", "1.0", "--gun.distribution", "eta"'* ]] && ok "dry-run eta range" || bad "dry-run eta: ${out}"
dry pigun --gun e- --momentum 5 --theta 80:100 --events 5000 >/dev/null && bad "accepted 5000 events without --large" || ok "refuses >1000 events without --large"
dry 'bad/name' --gun e- >/dev/null && bad "accepted an unsafe study name" || ok "refuses an unsafe study name"
dry x --events 3 >/dev/null && bad "accepted a run with no input" || ok "refuses a run with neither gun nor input"
dry x --gun e- --momentum 5 --theta 1:2 --run-dir /tmp/elsewhere >/dev/null && bad "caller overrode --run-dir" || ok "refuses caller-supplied --run-dir"
[[ ! -e "${WS}/study/pigun" && ! -e "${WS}/study/dis" ]] && ok "dry runs create no folders" || bad "dry run created folders"
( cd "${WS}" && "${RUN}" analyze "${TMP}" ) >/dev/null 2>&1 && bad "analyze accepted a folder without config.json" || ok "analyze refuses a non-run folder"

# --- dev: user plugins (the stub eic-shell stands in for the container build) -------
dev() { (cd "${WS}" && "${RUN}" dev "$@" 2>&1); }
real() { (cd "${WS}" && "${RUN}" simulate "$@" 2>&1); }   # plugin refusals come before any container call
out="$( (cd "${WS}" && EPIC_RUN_DRYRUN=1 "${RUN}" dev new-plugin drynew --factory 2>&1) )"
[[ "${out}" == *"dry run: would write"* && ! -e "${WS}/dev" ]] && ok "dev new-plugin dry run writes nothing" || bad "dev new-plugin dry run: ${out}"
dev new-plugin myproc >/dev/null && [[ -f "${WS}/dev/plugins/myproc/myproc.cc" ]] \
  && grep -q 'class myprocProcessor' "${WS}/dev/plugins/myproc/myproc.cc" && ! grep -rq '@NAME@' "${WS}/dev/plugins/myproc" \
  && ok "dev new-plugin writes a processor starter with the name filled in" || bad "dev new-plugin processor"
out="$(dev new-plugin myfac --factory)"
[[ "${out}" == *"myfac:myfacHighMomentumParticles:pMin"* ]] && grep -q 'JOmniFactory<myfac_factory' "${WS}/dev/plugins/myfac/myfac.cc" \
  && ok "dev new-plugin --factory names its collection and parameter" || bad "dev new-plugin factory: ${out}"
dev new-plugin 9bad >/dev/null && bad "accepted plugin name 9bad" || ok "dev new-plugin refuses a name that is not a C++ identifier"
dev new-plugin myproc >/dev/null && bad "overwrote an existing plugin" || ok "dev new-plugin never overwrites"
[[ "$(dev status)" == *"myproc"*"not built"* ]] && ok "dev status: not built" || bad "dev status not built: $(dev status)"
plug=(--gun pi+ --momentum 5 --theta 80:100 --seed 3 --reconstruct --plugins myproc)
out="$(real pigun "${plug[@]}")" && bad "ran with an unbuilt plugin" || { [[ "${out}" == *"plugin myproc: not built"* ]] && ok "refuses an unbuilt plugin" || bad "unbuilt message: ${out}"; }
out="$(dry pigun "${plug[@]}")" && [[ "${out}" == *"dry run: plugin myproc: not built"* && "${out}" == *'"-Pplugins=myproc"'* ]] \
  && ok "a dry run previews a plan whose plugin is not built yet" || bad "dry run with unbuilt plugin: ${out}"
out="$( (cd "${WS}" && EPIC_RUN_DRYRUN=1 "${RUN}" dev build myproc 2>&1) )"
[[ "${out}" == *"dry run: would build"* && ! -e "${WS}/dev/plugins/myproc/build" && ! -e "${WS}/dev/plugins/myproc/.epic-build" ]] \
  && ok "dev build dry run builds nothing" || bad "dev build dry run: ${out}"
mkdir -p "${WS}/dev/EICrecon_MY/plugins"; touch "${WS}/dev/EICrecon_MY/plugins/myproc.so"
dev build myproc >/dev/null && [[ "$(sed -n 's/^tag=//p' "${WS}/dev/plugins/myproc/.epic-build")" == 26.01.0-stable ]] \
  && grep -qx 'eicrecon=image' "${WS}/dev/plugins/myproc/.epic-build" \
  && ok "dev build writes a stamp with tag and EICrecon" || bad "dev build stamp"
[[ "$(dev status)" == *"myproc"*"ready"* ]] && ok "dev status: ready" || bad "dev status ready: $(dev status)"
out="$(dry pigun "${plug[@]}" --set myproc:x=1 --keep CollA,CollB)"
has_all "${out}" '"-Pplugins=myproc"' '"-Pmyproc:x=1"' '"-Ppodio:output_include_collections=CollA,CollB"' \
  && [[ "${out}" != *histsfile* ]] \
  && ok "dry-run reconstruct argv with --plugins, --set, --keep (no -Phistsfile: unused it is fatal)" || bad "dry-run plugin argv: ${out}"
dry pigun "${plug[@]}" --set podio:Output_File=x.root >/dev/null && bad "--set changed a wrapper-owned key" || ok "--set refuses keys epic-run owns"
dry pigun --gun pi+ --momentum 5 --theta 80:100 --plugins myproc >/dev/null && bad "--plugins without --reconstruct" || ok "--plugins needs --reconstruct"
dry pigun "${plug[@]}" --local-json '[]' >/dev/null && bad "caller set --local-json" || ok "refuses caller-supplied --local-json"
mkdir -p "${WS}/dev/plugins/myproc/build"; touch "${WS}/dev/plugins/myproc/build/junk.o"
out="$(dry pigun "${plug[@]}")" && [[ "${out}" != *"dry run: plugin"* ]] && ok "build products do not make a plugin stale" || bad "build/ changes made the plugin stale: ${out}"
echo "// edit" >> "${WS}/dev/plugins/myproc/myproc.cc"
out="$(real pigun "${plug[@]}")" && bad "ran with a stale plugin" || { [[ "${out}" == *"source changed since the last build"* ]] && ok "refuses a plugin edited after its build" || bad "stale message: ${out}"; }
dev build myproc >/dev/null; sed -i.bak 's/^tag=.*/tag=25.10.0-stable/' "${WS}/dev/plugins/myproc/.epic-build"
out="$(real pigun "${plug[@]}")" && bad "ran a plugin built for another tag" || { [[ "${out}" == *"built for tag 25.10.0-stable"* ]] && ok "refuses a plugin built for another tag" || bad "tag message: ${out}"; }
[[ ! -e "${WS}/study/pigun" ]] && ok "plugin dry runs and refused runs create no folders" || bad "plugin dry or refused run created folders"

# --- generate (Pythia 8 DIS with beam effects) and dev/epic (local geometry) ------
out="$(dry gen --generate pythia8-dis --beams 10x100 --events 5 --seed 42)"
has_all "${out}" '"runBeamShapeHepMC", "generator.cmnd", "1", "100", "10", "-0.025"' '"$DETECTOR_PATH/epic_craterlake_10x100.xml"' \
  '"--inputFiles", "gen.hepmc"' '"Beams:sigmapxA = 0.00022"' '"Random:seed = 42"' '"Main:numberOfEvents = 10"' '"TimeShower:QEDshowerByL = off"' \
  && ok "generate dry run: beam-effect Pythia, the beams' config, npsim reads gen.hepmc" || bad "generate dry run: ${out}"
[[ "$(dry gen --generate pythia8-dis --beams 18x275 --beam-config hiAcc)" == *'"2", "275", "18"'* ]] && ok "generate hiAcc flag and beams" || bad "generate hiAcc"
dry gen --generate pythia8-dis --beams 10x110 >/dev/null && bad "accepted beams without spread values" || ok "generate refuses beams it has no spreads for"
dry gen --generate pythia8-dis --beams 10x100 --seed 900000001 >/dev/null && bad "accepted a seed above Pythia's maximum" || ok "generate refuses seeds above 900000000"
dry gen --generate pythia8-dis --beams 10x100 --gun pi+ >/dev/null && bad "--generate with --gun" || ok "--generate excludes --gun and --input"
dry gen --generate pythia8-dis --beams 10x100 --skip 2 >/dev/null && bad "--generate with --skip" || ok "--generate refuses --skip"
dry gen --gun pi+ --momentum 5 --theta 80:100 --beams 10x100 >/dev/null && bad "--beams without --generate" || ok "--beams needs --generate"

out="$(real geo --gun pi+ --momentum 5 --theta 80:100 --dev epic)" && bad "ran --dev epic with no dev/epic" \
  || { [[ "${out}" == *"no dev/epic"* && ! -e "${WS}/study/geo" ]] && ok "--dev epic without dev/epic is refused before any folder" || bad "no dev/epic: ${out}"; }
out="$(dry geo --gun pi+ --momentum 5 --theta 80:100 --dev epic)"
[[ "${out}" == *"dry run: dev/epic: no dev/epic"* && "${out}" == *'"geometry": "dev/epic"'* ]] && ok "dry run previews --dev epic with a note" || bad "dry --dev epic: ${out}"
out="$(dry geo --gun pi+ --momentum 5 --theta 80:100 --dev eicrecon)" && bad "--dev eicrecon without --reconstruct" \
  || { [[ "${out}" == *"add --reconstruct"* ]] && ok "--dev eicrecon needs --reconstruct" || bad "--dev eicrecon message: ${out}"; }
dry geo --gun pi+ --momentum 5 --theta 80:100 --dev foo >/dev/null && bad "accepted --dev foo" || ok "--dev takes epic, eicrecon or both"
dry geo --gun pi+ --momentum 5 --theta 80:100 --local-epic-json '{}' >/dev/null && bad "caller set --local-epic-json" || ok "refuses caller-supplied --local-epic-json"
dev get epic --url http://example.org/epic >/dev/null && bad "dev get accepted http://" || ok "dev get refuses a non-https URL"
dev get epic --ref '-c' >/dev/null && bad "dev get accepted an option-like ref" || ok "dev get refuses an option-like ref"
out="$( (cd "${WS}" && EPIC_RUN_DRYRUN=1 "${RUN}" dev get epic 2>&1) )"
[[ "${out}" == *"would clone https://github.com/eic/epic"* && ! -e "${WS}/dev/epic" ]] && ok "dev get dry run clones nothing" || bad "dev get dry run: ${out}"
dev new-plugin EPIC >/dev/null && bad "a plugin took the name epic" || ok "dev new-plugin reserves epic"
mkdir -p "${WS}/dev/epic/install/bin" "${WS}/dev/epic/compact"
echo 'project(epic)' > "${WS}/dev/epic/CMakeLists.txt"; echo '<lccdd/>' > "${WS}/dev/epic/compact/a.xml"; touch "${WS}/dev/epic/install/bin/thisepic.sh"
[[ "$(dev status)" == *epic*"not built"* ]] && ok "dev status: epic not built" || bad "dev status epic: $(dev status)"
dev build epic >/dev/null && grep -qx 'kind=epic' "${WS}/dev/epic/.epic-build" && ok "dev build epic writes a kind=epic stamp" || bad "dev build epic stamp"
out="$(dry geo --gun pi+ --momentum 5 --theta 80:100 --dev epic)"
[[ "$(dev status)" == *epic*ready* && "${out}" != *"dry run: dev/epic"* ]] && ok "built dev/epic is ready" || bad "dev/epic ready: $(dev status) ${out}"
out="$(real geostub --gun pi+ --momentum 5 --theta 80:100 --dev epic)"
[[ "${out}" == *"__epic_local=${WS}/dev/epic/install"* && "${out}" == *"is not active"* && "${out}" == *"no libepic.so of dev/epic"* && "${out}" == *'--local-epic-json \{\"path\":\"dev/epic\"'* ]] \
  && ok "--dev epic sends the local prelude and its guard into the container" || bad "local prelude missing: ${out}"
rm -rf "${WS}/study/geostub"
mkdir -p "${WS}/dev/epic/build"; touch "${WS}/dev/epic/build/x.o"
[[ "$(dev status)" == *epic*ready* ]] && ok "build/ does not make dev/epic stale" || bad "build/ made dev/epic stale"
echo '<!-- edit -->' >> "${WS}/dev/epic/install/bin/thisepic.sh"
out="$(real geo --gun pi+ --momentum 5 --theta 80:100 --dev epic)" && bad "ran on an edited install/" \
  || { [[ "${out}" == *"changed since the last build"* ]] && ok "an edit in dev/epic/install makes it stale" || bad "install edit: ${out}"; }
dev build epic >/dev/null; echo '<!-- edit -->' >> "${WS}/dev/epic/compact/a.xml"
out="$(real geo --gun pi+ --momentum 5 --theta 80:100 --dev epic)" && bad "ran on edited sources" \
  || { [[ "${out}" == *"changed since the last build"* && ! -e "${WS}/study/geo" ]] && ok "a source edit makes dev/epic stale; no folder" || bad "source edit: ${out}"; }
dev overlaps --config epic_vertex_only >/dev/null && bad "overlaps ran on a stale dev/epic" || ok "dev overlaps refuses a stale dev/epic"
rm -rf "${WS}/dev/epic"

# dev/EICrecon (3c), with a fake build
reco=(--gun pi+ --momentum 5 --theta 80:100 --reconstruct --dev eicrecon)
out="$( (cd "${WS}" && EPIC_RUN_DRYRUN=1 "${RUN}" dev get eicrecon 2>&1) )"
[[ "${out}" == *"would clone https://github.com/eic/EICrecon"*"into dev/EICrecon"* && ! -e "${WS}/dev/EICrecon" ]] && ok "dev get eicrecon dry run clones nothing" || bad "dev get eicrecon dry run: ${out}"
out="$(real geo "${reco[@]}")" && bad "ran --dev eicrecon with no dev/EICrecon" \
  || { [[ "${out}" == *"no dev/EICrecon"* && ! -e "${WS}/study/geo" ]] && ok "--dev eicrecon without dev/EICrecon is refused before any folder" || bad "no dev/EICrecon: ${out}"; }
mkdir -p "${WS}/dev/EICrecon/install/bin" "${WS}/dev/EICrecon/src"
echo 'project(EICrecon)' > "${WS}/dev/EICrecon/CMakeLists.txt"; echo '// x' > "${WS}/dev/EICrecon/src/a.cc"; touch "${WS}/dev/EICrecon/install/bin/eicrecon-this.sh"
dev build eicrecon >/dev/null && grep -qx 'kind=eicrecon' "${WS}/dev/EICrecon/.epic-build" && [[ "$(dev status)" == *eicrecon*ready* ]] \
  && ok "dev build eicrecon writes a kind=eicrecon stamp; status ready" || bad "dev build eicrecon: $(dev status)"
out="$(real geostub "${reco[@]}")"
[[ "${out}" == *"__reco_local=\$(readlink -f ${WS}/dev/EICrecon/install)"* && "${out}" == *"dev/EICrecon is not active"* && "${out}" == *'--local-eicrecon-json \{\"path\":\"dev/EICrecon\"'* ]] \
  && ok "--dev eicrecon sends the local prelude and its guard into the container" || bad "eicrecon prelude: ${out}"
rm -rf "${WS}/study/geostub"
out="$(real geo "${reco[@]}" --plugins myproc)" && bad "ran image-built plugins with a local EICrecon" \
  || { [[ "${out}" == *"cannot run with --dev eicrecon"* ]] && ok "--plugins are refused with --dev eicrecon" || bad "plugins + local eicrecon: ${out}"; }
RD="${WS}/study/rd/runs/r1"; mkdir -p "${RD}"; echo '{"run_id": "r1", "stages": []}' > "${RD}/config.json"
out="$(cd "${WS}" && "${RUN}" reconstruct "${RD}" --dev epic 2>&1)" && bad "reconstruct took --dev epic" \
  || { [[ "${out}" == *"fixed when it is simulated"* ]] && ok "reconstruct refuses --dev epic" || bad "reconstruct --dev epic: ${out}"; }
echo '// edit' >> "${WS}/dev/EICrecon/src/a.cc"
out="$(cd "${WS}" && "${RUN}" reconstruct "${RD}" --dev eicrecon 2>&1)" && bad "reconstructed with an edited dev/EICrecon" \
  || { [[ "${out}" == *"dev/EICrecon changed since the last build"* ]] && ok "reconstruct refuses a stale dev/EICrecon" || bad "stale eicrecon: ${out}"; }
rm -rf "${WS}/dev/EICrecon" "${WS}/study/rd"

# --- feedback drafts: scrubbed, refused while unfilled or leaky, never sent in tests ---
FB="${WS}/study/fb/runs/r1"; mkdir -p "${FB}"; me="$(id -un)"; host="$(hostname)"
cat > "${FB}/config.json" <<EOF
{"run_id": "r1", "detector": {"config": "epic_craterlake", "version": "26.01.0"}, "events": 2, "seed": 5,
 "stages": [{"name": "simulate", "status": "failed", "exit_code": 1, "entries": null, "wall_s": 3.0, "error_lines": 1,
             "log": "simulate.log", "command": ["npsim", "--inputFiles", "${WS}/in.hepmc", "--x", "/Users/alice/d.root"]}]}
EOF
printf 'start on %s by %s\n[error] cannot open /Users/alice/d.root, mail bob@lab.example.org, 10.1.2.3\n' "${host}" "${me}" > "${FB}/simulate.log"
out="$(cd "${WS}" && "${RUN}" feedback study/fb/runs/r1 --title "npsim fails on my file" 2>&1)"
draft="$(head -1 <<<"${out}")"
if [[ -f "${draft}" && "${draft}" == "${WS}/feedback/"*"-npsim-fails-on-my-file.md" ]]; then
  ok "feedback writes a draft in feedback/"
  grep -qE "alice|bob@|10\.1\.2\.3|${WS}|${host%%.*}|\b${me}\b" "${draft}" && bad "draft leaks: $(grep -nE "alice|bob@|10\.1\.2|${WS}|${host%%.*}|\b${me}\b" "${draft}")" \
    || ok "draft has no paths, host, user, email or IP"
  has_all "$(cat "${draft}")" "| simulate | failed | 1 |" "<workspace>/in.hepmc" "/Users/<user>/d.root" "<email>" "Last 2 lines of simulate.log" \
    && ok "draft keeps the stage table, command and log tail" || bad "draft content: $(cat "${draft}")"
  ( cd "${WS}" && "${RUN}" feedback --send "${draft}" ) >/dev/null 2>&1 && bad "sent an unfilled draft" || ok "--send refuses unfilled sections"
  sed -i 's/^<!-- one or two sentences; no unpublished physics details -->$/Simulate a HepMC file./; s/^<!-- the failure, refusal, workaround or missing feature -->$/npsim failed./; s/^<!-- one or two sentences -->$/A clearer error./' "${draft}"
  mkdir -p "${TMP}/gh-no" "${TMP}/gh-yes"
  printf '#!/bin/sh\necho "$*" >> %s/gh-calls\nexit 1\n' "${TMP}" > "${TMP}/gh-no/gh"
  printf '#!/bin/sh\necho "$*" >> %s/gh-calls\nexit 0\n' "${TMP}" > "${TMP}/gh-yes/gh"; chmod +x "${TMP}"/gh-*/gh
  out="$(cd "${WS}" && PATH="${TMP}/gh-no:${PATH}" "${RUN}" feedback --send "${draft}" 2>&1)"
  [[ "$(tail -1 <<<"${out}")" == "https://github.com/zhaozhiwen/epic-helper/issues/new?template=agent-feedback.md&title=npsim+fails"* ]] \
    && ok "without gh login, --send prints an issue link" || bad "link: ${out}"
  out="$(cd "${WS}" && EPIC_RUN_DRYRUN=1 PATH="${TMP}/gh-yes:${PATH}" "${RUN}" feedback --send "${draft}" 2>&1)"
  [[ "${out}" == *"dry run: would file 'npsim fails on my file'"* ]] && ! grep -q "issue" "${TMP}/gh-calls" \
    && ok "dry run with gh logged in files nothing" || bad "dry-run send: ${out} / $(cat "${TMP}/gh-calls")"
  echo "contact carol@example.org" >> "${draft}"
  ( cd "${WS}" && PATH="${TMP}/gh-yes:${PATH}" "${RUN}" feedback --send "${draft}" ) >/dev/null 2>&1 && bad "sent a draft with an email" \
    || { ! grep -q "issue" "${TMP}/gh-calls" && ok "--send refuses a draft with an email, before gh" || bad "gh called on a leaky draft"; }
else
  bad "feedback draft: ${out}"
fi
rm -rf "${WS}/study/fb" "${WS}/feedback"

out="$(cd "${WS}" && "${RUN}" smoke 2>&1)"
grep -q "smoke: FAIL" <<<"${out}" && ok "smoke fails when the geometry version is not confirmed" || bad "smoke passed on a stub"

# --- install / default init without running the installer -------------------------
noagent=(env -u CLAUDECODE -u CODEX_THREAD_ID -u CODEX_CI CLAUDE_CONFIG_DIR="${TMP}/cc" CODEX_HOME="${TMP}/cx")
asclaude=(env -u CODEX_THREAD_ID -u CODEX_CI CLAUDECODE=1 CLAUDE_CONFIG_DIR="${TMP}/cc" CODEX_HOME="${TMP}/cx")
DATA="${TMP}/cc/plugins/data/epic-helper-epic-helper"
"${noagent[@]}" "${RUN}" install >/dev/null 2>&1 \
  && bad "install ran with no agent tool detected" || ok "install refuses with no agent tool"
"${asclaude[@]}" "${RUN}" install --tag 99.99.0-stable >/dev/null 2>&1 \
  && bad "install accepted a tag absent from cvmfs without --allow-download" || ok "install refuses a big download without --allow-download"
[[ ! -e "${DATA}/eic-shell/99.99.0-stable" ]] && ok "refused install created nothing" || bad "refused install left a prefix"
out="$("${asclaude[@]}" "${RUN}" install --tag 99.99.0-stable 2>&1)"
grep -q "5 GB download, 30 min, 25 GB temporary space" <<<"${out}" && ok "download refusal states the measured cost" || bad "refusal text: ${out}"
NOCV="${TMP}/epic-run-nocvmfs"; sed 's|^CVMFS_IMAGES=.*|CVMFS_IMAGES="/nonexistent/cvmfs"|' "${RUN}" > "${NOCV}"; chmod +x "${NOCV}"
mkdir -p "${TMP}/apt-tmp" "${TMP}/apt-cache"
out="$(APPTAINER_TMPDIR="${TMP}/apt-tmp" APPTAINER_CACHEDIR="${TMP}/apt-cache" "${NOCV}" doctor 2>&1)"
grep -q "^temp space: .* at ${TMP}/apt-tmp " <<<"${out}" && grep -q "^image cache: .* at ${TMP}/apt-cache " <<<"${out}" \
  && ok "doctor without cvmfs reports temp space and the apptainer cache" || bad "doctor without cvmfs: ${out}"
sed -i 's/^NOCVMFS_TMP_GB=.*/NOCVMFS_TMP_GB=999999999/' "${NOCV}"
out="$(APPTAINER_TMPDIR="${TMP}/apt-tmp" APPTAINER_CACHEDIR="${TMP}/apt-cache" "${NOCV}" doctor 2>&1)" && rc=0 || rc=$?
(( rc != 0 )) && grep -q "export APPTAINER_TMPDIR and TMPDIR" <<<"${out}" \
  && ok "doctor flags too little temp space for a no-cvmfs build" || bad "short temp space not flagged: rc=${rc}"
"${asclaude[@]}" "${RUN}" install --tag 26.12-stable >/dev/null 2>&1 \
  && bad "install accepted a floating tag" || ok "install rejects a floating YY.MM-stable tag"
( cd "${WS}" && ALLOW_DOWNLOAD=1 "${asclaude[@]}" "${RUN}" init --tag 99.99.0-stable ) >/dev/null 2>&1 \
  && bad "ALLOW_DOWNLOAD in the environment bypassed the download gate" || ok "env ALLOW_DOWNLOAD does not bypass the gate"
if command -v apptainer >/dev/null || command -v singularity >/dev/null || command -v docker >/dev/null; then
  mkdir -p "${TMP}/ro/plugins/data" "${TMP}/ro-ws"; chmod 555 "${TMP}/ro/plugins/data"
  out="$(cd "${TMP}/ro-ws" && env -u CODEX_THREAD_ID -u CODEX_CI CLAUDECODE=1 CLAUDE_CONFIG_DIR="${TMP}/ro" \
         "${RUN}" init --tag 99.99.0-stable --allow-download 2>&1)" && rc=0 || rc=$?
  (( rc != 0 )) && grep -q 'cannot create' <<<"${out}" && ! grep -q 'downloading\|installer finished' <<<"${out}" \
    && [[ ! -e "${TMP}/ro-ws/.epic-workspace" ]] \
    && ok "init stops at a read-only data dir with the real cause" || bad "read-only data dir: rc=${rc} ${out}"
  chmod 755 "${TMP}/ro/plugins/data"
fi
mkdir -p "${DATA}/eic-shell/${tag}"
sed "s/^VERSION=.*/VERSION=${tag}/" "${STUB}" > "${DATA}/eic-shell/${tag}/eic-shell"; chmod +x "${DATA}/eic-shell/${tag}/eic-shell"
out="$("${asclaude[@]}" "${RUN}" install 2>/dev/null)"
[[ "${out}" == "eic-shell: ${DATA}/eic-shell/${tag}/eic-shell" ]] && ok "install skips an existing prefix" || bad "install on existing prefix: ${out}"
WS2="${TMP}/ws2"; mkdir -p "${WS2}"
( cd "${WS2}" && "${asclaude[@]}" "${RUN}" init ) >/dev/null 2>&1 \
  && [[ "$(sed -n 's/^tag=//p' "${WS2}/.epic-workspace")" == "${tag}" ]] \
  && ok "plain init records the plugin's install and default tag" || bad "plain init"
out="$("${noagent[@]}" "${RUN}" install 2>/dev/null)"
[[ -n "${out}" ]] && ok "plain terminal reuses an existing install read-only" || bad "plain terminal reuse"

# --- real container -------------------------------------------------------------
if (( CONTAINER )); then
  CWS="${TMP}/cws"; mkdir -p "${CWS}"
  DEV_SH="$("${ROOT}/tests/dev-eic-shell.sh")" || { bad "dev eic-shell"; DEV_SH=/nonexistent; }
  if ( cd "${CWS}" && "${RUN}" init --eic-shell "${DEV_SH}" ) 2>&1 | tail -3; then ok "real init"; else bad "real init"; fi
  if ( cd "${CWS}" && nice -n 19 "${RUN}" smoke ) 2>&1 | tee "${TMP}/smoke.txt" | tail -12; then
    grep -q "smoke: PASS" "${TMP}/smoke.txt" && ok "real smoke" || bad "real smoke"
    out="$(cd "${CWS}" && "${RUN}" exec printf '%s|' 'a b' "c'd" 2>/dev/null)"
    [[ "${out}" == "a b|c'd|" ]] && ok "real exec round-trips argv" || bad "real exec argv: ${out}"
    out="$(cd "${CWS}" && echo 'echo "LD=${LD_LIBRARY_PATH}"' | "${RUN}" shell 2>/dev/null)"
    [[ "${out}" == *"/epic-"*"/lib:"* ]] && ok "real shell keeps the detector libraries" || bad "real shell LD: ${out}"
  else
    bad "real smoke"
  fi
fi

echo "quick-test: ${pass} passed, ${fail} failed"
(( fail == 0 ))
