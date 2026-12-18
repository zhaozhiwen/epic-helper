#!/usr/bin/env bash
# Reco chain test (Phase 3c): a local EICrecon in a temp workspace. Clones EICrecon at the
# image's version with `dev get eicrecon`, builds it (about 11 min with -j 2), runs
# simulate --reconstruct --dev eicrecon, then adds a marker line to eicrecon's main() and
# checks that stale builds are refused, that the rebuilt eicrecon prints the marker, and
# that a run without --dev still uses the image's EICrecon.
# Needs cvmfs + apptainer + network, ~3 GB free memory; takes ~16 minutes. Run on request.
# Wrapped in a systemd MemoryMax scope when available (EPIC_TEST_MEM, default 3G).
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RUN="${ROOT}/scripts/epic-run"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/epic-helper-recochain.XXXXXX")"
trap 'rm -rf "${TMP}"' EXIT
pass=0; fail=0
ok()  { echo "[ok]   $*"; pass=$((pass + 1)); }
bad() { echo "[FAIL] $*"; fail=$((fail + 1)); }
run_dir() { sed -n 's/^run dir: //p' <<<"$1"; }
MARK="EPIC_HELPER_LOCAL_EICRECON_MARK"

cap=(nice -n 19)
if command -v systemd-run >/dev/null 2>&1 && systemd-run --user --scope -q true 2>/dev/null; then
  cap=(systemd-run --user --scope -q -p "MemoryMax=${EPIC_TEST_MEM:-3G}" -p MemorySwapMax=0 nice -n 19)
fi
gun=(--gun pi+ --momentum 5 --theta 80:100 --events 2)
LOCAL_PLUGINS="${TMP}/dev/EICrecon/install/lib/EICrecon/plugins"

cd "${TMP}" || exit 1
DEV_SH="$("${ROOT}/tests/dev-eic-shell.sh")" || { bad "dev eic-shell"; exit 1; }
"${RUN}" init --eic-shell "${DEV_SH}" >/dev/null 2>&1 && ok "init (dev eic-shell)" || { bad "init"; exit 1; }

out="$("${RUN}" dev get eicrecon 2>&1)"
grep -q "dev/EICrecon at " <<<"${out}" && [[ -f dev/EICrecon/CMakeLists.txt ]] && ok "dev get eicrecon (the image's version)" \
  || { bad "dev get eicrecon"; echo "${out}" | tail -5; exit 1; }
grep -q "at v[0-9]" <<<"${out}" && ok "default ref is v<image EICrecon version>" || bad "default ref: ${out}"

t0=${SECONDS}
"${cap[@]}" "${RUN}" dev build eicrecon -j 2 >/dev/null 2>"${TMP}/build.err" && ok "dev build eicrecon ($((SECONDS - t0)) s)" \
  || { bad "dev build eicrecon"; tail -5 "${TMP}/build.err"; exit 1; }
st="$("${RUN}" dev status)"
[[ "${st}" == *eicrecon*ready* && "${st}" != *dirty* ]] && ok "dev status: ready, git clean despite build/ and install/" || bad "dev status: ${st}"

out="$("${cap[@]}" "${RUN}" simulate reco "${gun[@]}" --seed 41 --reconstruct --dev eicrecon 2>&1)"
echo "${out}" | grep '^\[epic-stage\]'
d1="$(run_dir "${out}")"
grep -q "reconstruct: ok" <<<"${out}" && ok "simulate --reconstruct --dev eicrecon" || bad "chain on dev/EICrecon"
grep -q "from '${LOCAL_PLUGINS}/" "${d1}/reconstruct.log" && ! grep -q "from '/opt/local/lib/EICrecon/plugins/" "${d1}/reconstruct.log" \
  && ok "every EICrecon plugin loaded from dev/EICrecon/install" || bad "plugin paths in reconstruct.log"
python3 - "${d1}/config.json" <<'PY' && ok "config.json: the reconstruct stage records local.eicrecon" || bad "config.json local.eicrecon"
import json, sys
reco = [s for s in json.load(open(sys.argv[1]))["stages"] if s["name"] == "reconstruct"][0]
e = reco["local"]["eicrecon"]
assert e["path"] == "dev/EICrecon" and len(e["source_hash"]) == 16, e
PY

# A simulation-only run, then a readable change in eicrecon's main().
d2="$(run_dir "$("${cap[@]}" "${RUN}" simulate reco "${gun[@]}" --seed 42 2>&1)")"
sed -i -e "0,/ROOT::EnableThreadSafety();/s//ROOT::EnableThreadSafety();\n  std::cout << \"${MARK}\" << std::endl;/" \
  -e "0,/#include <string>/s//#include <string>\n#include <iostream>/" dev/EICrecon/src/utilities/eicrecon/eicrecon.cc
grep -q "${MARK}" dev/EICrecon/src/utilities/eicrecon/eicrecon.cc || bad "source edit did not apply"
"${RUN}" reconstruct "${d2}" --dev eicrecon >/dev/null 2>"${TMP}/stale.err" && bad "reconstructed with an edited, unbuilt dev/EICrecon" \
  || { grep -q "changed since the last build" "${TMP}/stale.err" && ! grep -q '"reconstruct"' "${d2}/config.json" \
       && ok "an edited dev/EICrecon is refused before any stage" || bad "stale refusal: $(cat "${TMP}/stale.err")"; }
t0=${SECONDS}
"${cap[@]}" "${RUN}" dev build eicrecon -j 2 >/dev/null 2>&1 && ok "incremental rebuild ($((SECONDS - t0)) s)" || bad "rebuild"
[[ "$("${RUN}" dev status)" == *"+dirty"* ]] && ok "dev status shows the edit as git +dirty" || bad "dirty flag: $("${RUN}" dev status)"
"${cap[@]}" "${RUN}" reconstruct "${d2}" --dev eicrecon >/dev/null 2>&1 && grep -q "${MARK}" "${d2}/reconstruct.log" \
  && ok "reconstruct <run> --dev eicrecon ran the edited eicrecon" || bad "marker missing from reconstruct.log"

out="$("${cap[@]}" "${RUN}" simulate reco "${gun[@]}" --seed 43 --reconstruct 2>&1)"
d3="$(run_dir "${out}")"
grep -q "reconstruct: ok" <<<"${out}" && ! grep -q "${MARK}" "${d3}/reconstruct.log" && grep -q "from '/opt/local/lib/EICrecon/plugins/" "${d3}/reconstruct.log" \
  && ok "a run without --dev uses the image's EICrecon" || bad "image run"

echo "reco-chain-test: ${pass} passed, ${fail} failed"
(( fail == 0 ))
