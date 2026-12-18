#!/usr/bin/env bash
# Geo chain test (Phase 3b): a local epic geometry in a temp workspace. Clones epic at the
# image's version with `dev get epic`, builds it, checks overlaps, runs simulate --dev epic
# --reconstruct, then moves vertex barrel layer 0 from 38 to 40 mm and checks that the hits
# follow, that stale builds are refused, and that a run keeps the geometry it was simulated on.
# Needs cvmfs + apptainer + network, ~3 GB free memory; takes ~10 minutes.
# Wrapped in a systemd MemoryMax scope when available (EPIC_TEST_MEM, default 3G).
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RUN="${ROOT}/scripts/epic-run"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/epic-helper-geochain.XXXXXX")"
trap 'rm -rf "${TMP}"' EXIT
pass=0; fail=0
ok()  { echo "[ok]   $*"; pass=$((pass + 1)); }
bad() { echo "[FAIL] $*"; fail=$((fail + 1)); }
run_dir() { sed -n 's/^run dir: //p' <<<"$1"; }

cap=(nice -n 19)
if command -v systemd-run >/dev/null 2>&1 && systemd-run --user --scope -q true 2>/dev/null; then
  cap=(systemd-run --user --scope -q -p "MemoryMax=${EPIC_TEST_MEM:-3G}" -p MemorySwapMax=0 nice -n 19)
fi
gun=(--gun pi+ --momentum 5 --eta=-0.2:0.2)

# Smallest transverse radius (mm) of VertexBarrelHits in a run's sim output.
min_vtx_r() {
  "${RUN}" exec "cd $(printf %q "$1") && python3 -c \"
import uproot, numpy as np, awkward as ak
t = uproot.open('sim.edm4hep.root')['events']
x = ak.flatten(t['VertexBarrelHits.position.x'].array()); y = ak.flatten(t['VertexBarrelHits.position.y'].array())
print('RMIN', round(float(np.min(np.hypot(x, y))), 2) if len(x) else 'none')
\" 2>/dev/null" 2>/dev/null | sed -n 's/^RMIN //p'
}

cd "${TMP}" || exit 1
DEV_SH="$("${ROOT}/tests/dev-eic-shell.sh")" || { bad "dev eic-shell"; exit 1; }
"${RUN}" init --eic-shell "${DEV_SH}" >/dev/null 2>&1 && ok "init (dev eic-shell)" || { bad "init"; exit 1; }

out="$("${RUN}" simulate geo "${gun[@]}" --events 1 --dev epic 2>&1)" && bad "simulate --dev epic ran without dev/epic" \
  || { [[ ! -d study/geo/runs ]] || [[ -z "$(ls study/geo/runs)" ]]; } && ok "simulate --dev epic refused before dev get" || bad "refusal: ${out}"

out="$("${RUN}" dev get epic 2>&1)"
[[ -f dev/epic/CMakeLists.txt ]] && grep -q "dev/epic at " <<<"${out}" && ok "dev get epic (the image's version)" || { bad "dev get epic"; echo "${out}" | tail -5; exit 1; }
"${RUN}" dev get epic >/dev/null 2>&1 && bad "dev get epic overwrote dev/epic" || ok "dev get epic refuses an existing dev/epic"
[[ "$("${RUN}" dev status)" == *epic*"not built"* ]] && ok "dev status: epic not built" || bad "dev status: $("${RUN}" dev status)"

"${cap[@]}" "${RUN}" dev build epic -j 2 >/dev/null 2>"${TMP}/build.err" && ok "dev build epic" \
  || { bad "dev build epic"; tail -5 "${TMP}/build.err"; exit 1; }
st="$("${RUN}" dev status)"
[[ "${st}" == *epic*ready* && "${st}" != *dirty* ]] && ok "dev status: ready, git clean despite build/ and install/" || bad "dev status: ${st}"

out="$("${cap[@]}" "${RUN}" dev overlaps --config epic_vertex_only 2>&1)"
grep -q "overlaps: none" <<<"${out}" && [[ -f dev/checks/epic/overlaps-epic_vertex_only.log ]] \
  && ok "dev overlaps: none in epic_vertex_only, log outside dev/epic" || bad "overlaps: ${out}"
out="$("${cap[@]}" "${RUN}" dev display --config epic_vertex_only 2>&1)"
[[ "${out}" == *"geometry file: dev/checks/epic/epic_vertex_only.root"* && -s dev/checks/epic/epic_vertex_only.root ]] \
  && ok "dev display exported the geometry for the web viewer" || bad "dev display: ${out}"
[[ "$("${RUN}" dev status)" == *epic*ready* ]] && ok "checks leave the build fresh" || bad "a check made dev/epic stale"

# Full chain on the local geometry.
out="$("${cap[@]}" "${RUN}" simulate geo "${gun[@]}" --events 2 --seed 21 --reconstruct --dev epic 2>&1)"
echo "${out}" | grep '^\[epic-stage\]'
d1="$(run_dir "${out}")"
grep -q "reconstruct: ok" <<<"${out}" && ok "simulate --reconstruct --dev epic" || bad "chain on dev/epic"
python3 - "${d1}/config.json" "${TMP}" <<'PY' && ok "config.json: geometry dev/epic, detector.path in dev/epic/install, local.epic hash" || bad "config.json geometry record"
import json, sys
c = json.load(open(sys.argv[1]))
assert c["geometry"] == "dev/epic", c["geometry"]
assert c["detector"]["path"].startswith(sys.argv[2] + "/dev/epic/install/"), c["detector"]["path"]
assert len(c["local"]["epic"]["source_hash"]) == 16 and c["local"]["epic"]["path"] == "dev/epic"
PY
grep -q "${TMP}/dev/epic/install/share/epic/epic_craterlake.xml" "${d1}/reconstruct.log" \
  && ok "eicrecon loaded the local geometry" || bad "reconstruct.log does not name dev/epic"
python3 - "${d1}/config.json" "${TMP}" <<'PY' && ok "npsim ran on the local XML" || bad "npsim geometry"
import json, sys
sim = [s for s in json.load(open(sys.argv[1]))["stages"] if s["name"] == "simulate"][0]["command"]
assert sim[sim.index("--compactFile") + 1] == sys.argv[2] + "/dev/epic/install/share/epic/epic_craterlake.xml", sim
PY

# A simulation-only run, and the baseline layer-0 radius on the unedited geometry.
d2="$(run_dir "$("${cap[@]}" "${RUN}" simulate geo "${gun[@]}" --events 2 --seed 22 --config epic_vertex_only --dev epic 2>&1)")"
r_before="$(min_vtx_r "${d2}")"

sed -i 's|name="VertexBarrelModL0_rmin" value="38\*mm"|name="VertexBarrelModL0_rmin" value="40*mm"|' dev/epic/compact/tracking/vertex_barrel.xml
grep -q 'VertexBarrelModL0_rmin" value="40\*mm"' dev/epic/compact/tracking/vertex_barrel.xml || bad "geometry edit did not apply"
n_before="$(ls study/geo/runs | wc -l)"
"${RUN}" simulate geo "${gun[@]}" --events 1 --dev epic >/dev/null 2>&1 && bad "simulated on an edited, unbuilt dev/epic" \
  || { [[ "$(ls study/geo/runs | wc -l)" == "${n_before}" ]] && ok "edited dev/epic is refused before any run folder" || bad "stale refusal left a folder"; }
"${cap[@]}" "${RUN}" dev build epic -j 2 >/dev/null 2>&1 && ok "rebuild after the edit" || bad "rebuild"
[[ "$("${RUN}" dev status)" == *"+dirty"* ]] && ok "dev status shows the edit as git +dirty" || bad "dirty flag: $("${RUN}" dev status)"
"${RUN}" reconstruct "${d2}" >/dev/null 2>"${TMP}/reco.err" && bad "reconstructed a run on a changed geometry" \
  || { grep -q "changed since this run was simulated" "${TMP}/reco.err" && ! grep -q '"reconstruct"' "${d2}/config.json" \
       && ok "reconstruct refuses a run whose geometry changed" || bad "geometry-change refusal: $(cat "${TMP}/reco.err")"; }

d3="$(run_dir "$("${cap[@]}" "${RUN}" simulate geo "${gun[@]}" --events 2 --seed 22 --config epic_vertex_only --dev epic 2>&1)")"
r_after="$(min_vtx_r "${d3}")"
d4="$(run_dir "$("${cap[@]}" "${RUN}" simulate geo "${gun[@]}" --events 2 --seed 22 --config epic_vertex_only 2>&1)")"
r_image="$(min_vtx_r "${d4}")"
echo "       layer-0 min hit radius: before ${r_before} mm, after ${r_after} mm, image ${r_image} mm"
python3 -c "import sys; b, a, i = map(float, sys.argv[1:]); sys.exit(not (37.5 < b < 39.5 and 39.5 < a < 41.5 and abs(i - b) < 0.5))" \
  "${r_before}" "${r_after}" "${r_image}" 2>/dev/null \
  && ok "the 38 -> 40 mm edit moved the hits; a run without --dev still uses the image" || bad "hit radii"
grep -q '"geometry": "image"' "${d4}/config.json" && ok "a run without --dev records geometry image" || bad "image run record"

echo "geo-chain-test: ${pass} passed, ${fail} failed"
(( fail == 0 ))
