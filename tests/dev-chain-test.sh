#!/usr/bin/env bash
# Dev chain test (Phase 3a): real user plugins in a temp workspace. Builds a processor
# and a factory starter with `dev build`, runs simulate --reconstruct with both, and checks
# the new collection, the parameter, hists.root, config.json and the stale-build refusal.
# Needs cvmfs + apptainer and ~3 GB free memory; takes ~3 minutes.
# Wrapped in a systemd MemoryMax scope when available (EPIC_TEST_MEM, default 3G).
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RUN="${ROOT}/scripts/epic-run"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/epic-helper-devchain.XXXXXX")"
trap 'rm -rf "${TMP}"' EXIT
pass=0; fail=0
ok()  { echo "[ok]   $*"; pass=$((pass + 1)); }
bad() { echo "[FAIL] $*"; fail=$((fail + 1)); }

cap=(nice -n 19)
if command -v systemd-run >/dev/null 2>&1 && systemd-run --user --scope -q true 2>/dev/null; then
  cap=(systemd-run --user --scope -q -p "MemoryMax=${EPIC_TEST_MEM:-3G}" -p MemorySwapMax=0 nice -n 19)
fi

cd "${TMP}" || exit 1
DEV_SH="$("${ROOT}/tests/dev-eic-shell.sh")" || { bad "dev eic-shell"; exit 1; }
"${RUN}" init --eic-shell "${DEV_SH}" >/dev/null 2>&1 && ok "init (dev eic-shell)" || { bad "init"; exit 1; }
"${RUN}" dev new-plugin tproc >/dev/null && "${RUN}" dev new-plugin tfac --factory >/dev/null \
  && ok "dev new-plugin (processor, factory)" || bad "dev new-plugin"
for p in tproc tfac; do
  "${cap[@]}" "${RUN}" dev build "${p}" >/dev/null 2>"${TMP}/build-${p}.err" && ok "dev build ${p}" \
    || { bad "dev build ${p}"; tail -5 "${TMP}/build-${p}.err"; }
done
[[ "$("${RUN}" dev status)" == *tfac*ready*tproc*ready* ]] && ok "dev status: both ready" || bad "dev status: $("${RUN}" dev status)"

out="$("${cap[@]}" "${RUN}" simulate devchain --gun pi+ --momentum 1:10 --theta 60:120 --multiplicity 2 \
       --events 4 --seed 11 --reconstruct --plugins tproc,tfac \
       --set tfac:tfacHighMomentumParticles:pMin=5.0 --keep tfacHighMomentumParticles 2>&1)"
echo "${out}" | grep '^\[epic-stage\]'
d="$(sed -n 's/^run dir: //p' <<<"${out}")"
grep -q "reconstruct: ok" <<<"${out}" && ok "simulate --reconstruct with both plugins" || bad "reconstruct with plugins"

# Inside the container: the podio reader resolves the factory's subset collection.
check="$("${RUN}" exec "cd $(printf %q "${d}") && python3 -c \"
from podio.reading import get_reader
import uproot
n_all = n_above = n_sel = 0; low = []
for fr in get_reader('reco.edm4eic.root').get('events'):
    ps = [(lambda m: (m.x**2 + m.y**2 + m.z**2) ** 0.5)(p.getMomentum()) for p in fr.get('ReconstructedChargedParticles')]
    sel = [(lambda m: (m.x**2 + m.y**2 + m.z**2) ** 0.5)(p.getMomentum()) for p in fr.get('tfacHighMomentumParticles')]
    n_all += len(ps); n_above += sum(p > 5.0 for p in ps); n_sel += len(sel); low += [p for p in sel if p <= 5.0]
h = uproot.open('hists.root')['tproc_p']
print('CHECK', n_all, n_above, n_sel, len(low), int(h.values().sum()), len(fr.getAvailableCollections()) > 100)
\" 2>/dev/null" 2>/dev/null | sed -n 's/^CHECK //p')"
read -r n_all n_above n_sel n_low n_hist many <<<"${check:-x x x x x x}"
echo "       charged ${n_all}, above 5 GeV ${n_above}, selected ${n_sel}, hists.root entries ${n_hist}"
[[ "${n_sel}" == "${n_above}" && "${n_low}" == 0 && "${n_all}" =~ ^[0-9]+$ && "${n_all}" -gt "${n_sel}" ]] \
  && ok "factory collection holds exactly the particles above pMin=5 (the --set took effect)" || bad "factory selection: ${check}"
[[ "${many}" == True ]] && ok "--keep added the collection without dropping the default output" || bad "--keep: ${check}"
[[ "${n_hist}" == "${n_all}" ]] && ok "processor filled hists.root with every charged particle" || bad "hists.root: ${check}"
python3 - "${d}/config.json" <<'PY' && ok "config.json records the plugins with their source hashes" || bad "config.json local block"
import json, sys
c = json.load(open(sys.argv[1]))
reco = [s for s in c["stages"] if s["name"] == "reconstruct"][0]
names = [p["name"] for p in reco["local"]["plugins"]]
assert names == ["tproc", "tfac"] and all(len(p["source_hash"]) == 16 and p["eicrecon"] == "image" for p in reco["local"]["plugins"])
assert "-Pplugins=tproc,tfac" in reco["command"]
PY

# Standalone reconstruct of a simulation-only run: a stale plugin is refused, a rebuilt one runs.
out="$("${cap[@]}" "${RUN}" simulate devchain --gun pi+ --momentum 5 --theta 80:100 --events 1 --seed 12 2>&1)"
d2="$(sed -n 's/^run dir: //p' <<<"${out}")"
echo "// edited" >> "${TMP}/dev/plugins/tproc/tproc.cc"
"${RUN}" reconstruct "${d2}" --plugins tproc >/dev/null 2>&1 && bad "reconstruct ran a stale plugin" \
  || { grep -q '"reconstruct"' "${d2}/config.json" && bad "stale refusal still recorded a stage" || ok "reconstruct refuses a stale plugin and records nothing"; }
"${cap[@]}" "${RUN}" dev build tproc >/dev/null 2>&1 \
  && "${cap[@]}" "${RUN}" reconstruct "${d2}" --plugins tproc --set tproc:unused_check=1 >/dev/null 2>&1 \
  && bad "a mistyped --set key was not caught by eicrecon" || ok "eicrecon rejects an unknown --set key (exit 1)"
d3="$(sed -n 's/^run dir: //p' <<<"$("${cap[@]}" "${RUN}" simulate devchain --gun pi+ --momentum 5 --theta 80:100 --events 1 --seed 13 2>&1)")"
# A factory alone opens no histogram file; this once failed on an unused -Phistsfile.
"${cap[@]}" "${RUN}" reconstruct "${d3}" --plugins tfac --keep tfacHighMomentumParticles >/dev/null 2>&1 \
  && grep -q '"tfac"' "${d3}/config.json" && [[ ! -e "${d3}/hists.root" ]] \
  && ok "reconstruct <run> with a factory plugin alone" || bad "standalone reconstruct with only a factory"
"${RUN}" dev new-plugin tracking >/dev/null 2>&1
out="$("${cap[@]}" "${RUN}" dev build tracking 2>&1)" && bad "built a plugin named like an image plugin" \
  || { grep -q "already has a plugin named tracking" <<<"${out}" && ok "dev build refuses an image plugin's name" || bad "name clash message: ${out}"; }

echo "// edited" >> "${TMP}/dev/plugins/tfac/tfac.cc"
runs_before="$(ls "${TMP}/study/devchain/runs" | wc -l)"
"${RUN}" simulate devchain --gun pi+ --momentum 5 --theta 80:100 --events 1 --reconstruct --plugins tfac >/dev/null 2>&1 \
  && bad "ran with a plugin edited after its build" \
  || { [[ "$(ls "${TMP}/study/devchain/runs" | wc -l)" == "${runs_before}" ]] && ok "stale plugin refused before any run folder" || bad "stale refusal left a folder"; }

echo "dev-chain-test: ${pass} passed, ${fail} failed"
(( fail == 0 ))
