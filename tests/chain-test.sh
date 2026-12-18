#!/usr/bin/env bash
# Chain test: real simulate --reconstruct + analyze (1 pi+ event), then a generated
# Pythia 8 DIS run (2 events, simulation only), in a temp workspace.
# Needs cvmfs + apptainer and ~3 GB free memory; takes ~4 minutes.
# Wrapped in a systemd MemoryMax scope when available (EPIC_TEST_MEM, default 3G).
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RUN="${ROOT}/scripts/epic-run"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/epic-helper-chain.XXXXXX")"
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
out="$("${cap[@]}" "${RUN}" simulate chain --gun pi+ --momentum 5 --theta 80:100 --events 1 --seed 1 --reconstruct 2>&1)"
echo "${out}" | grep '^\[epic-stage\]'
d="$(sed -n 's/^run dir: //p' <<<"${out}")"
grep -q "simulate: ok" <<<"${out}" && ok "simulate (1 event)" || bad "simulate"
grep -q "reconstruct: ok" <<<"${out}" && ok "reconstruct" || bad "reconstruct"
if [[ -n "${d}" ]] && "${RUN}" analyze "${d}" >/dev/null 2>&1 && [[ -f "${d}/summary.json" && -f "${d}/gen_p.png" ]]; then
  ok "analyze wrote summary.json and PNG"
else
  bad "analyze"
fi
python3 - "${d}/config.json" <<'PY' && ok "config.json records image, detector, seed, stages" || bad "config.json content"
import json, sys
c = json.load(open(sys.argv[1]))
assert c["image"].startswith("jug_") and c["detector"]["version"] and c["seed"] == 1
assert [s["name"] for s in c["stages"]] == ["simulate", "reconstruct", "analyze"]
assert all(s["status"] == "ok" for s in c["stages"])
PY
"${RUN}" reconstruct "${d}" >/dev/null 2>&1 && bad "second reconstruct was allowed" || ok "second reconstruct refused"
"${RUN}" simulate junk --gun e- --momentum 5 --theta 80:100 --events 1 --config nonexistent >/dev/null 2>&1 \
  && bad "nonexistent config accepted" || { [[ ! -e "${TMP}/study/junk" ]] && ok "rejected run leaves no folder" || bad "rejected run left study/junk"; }

# Generated DIS: two seeds give independent beam effects; the run records them.
declare -A g
for s in 31 32; do
  out="$("${cap[@]}" "${RUN}" simulate gen --generate pythia8-dis --beams 10x100 --events 2 --seed "${s}" 2>&1)"
  g[${s}]="$(sed -n 's/^run dir: //p' <<<"${out}")"
  grep -q "generate: ok" <<<"${out}" && grep -q "simulate: ok" <<<"${out}" && ok "generate + simulate, seed ${s}" || bad "generate seed ${s}: ${out}"
done
python3 - "${g[31]}" "${g[32]}" <<'PY' && ok "generated runs: beam-matched config, recorded beams, independent beam effects" || bad "generated run record"
import json, sys
a, b = (json.load(open(f"{d}/config.json")) for d in sys.argv[1:])
assert a["detector"]["config"] == "epic_craterlake_10x100" and a["input"]["beams_gev"] == "10x100"
assert [s["name"] for s in a["stages"]] == ["generate", "simulate"] and a["stages"][1]["command"][-1] == "gen.hepmc"
def vtx(d):
    return [l.split()[-4:-1] for l in open(f"{d}/gen.hepmc") if l.startswith("V ") and "@" in l][0]
assert vtx(sys.argv[1]) != vtx(sys.argv[2]), "same first vertex for two seeds"
assert "Random:seed = 31" in open(f"{sys.argv[1]}/generator.cmnd").read()
PY

echo "chain-test: ${pass} passed, ${fail} failed"
(( fail == 0 ))
