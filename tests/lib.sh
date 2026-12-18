# tests/lib.sh: sourced by tests/install-test.sh. A clean Claude Code and Codex
# in a throwaway sandbox (fake HOME, whitelisted env); the operator's real
# ~/.claude and ~/.codex are never touched (state_sum checks it).

N_PASS=0; T_LAST=${SECONDS}
pass() { printf '  [PASS] %s (%ss)\n' "$*" "$((SECONDS - T_LAST))"; T_LAST=${SECONDS}; N_PASS=$((N_PASS + 1)); }
fail() { printf '\n[FAIL] %s\n' "$*" >&2; exit 1; }
log()  { printf '\n--- %s ---\n' "$*"; }
require() { command -v "$1" >/dev/null 2>&1 || fail "$1 not found on PATH"; }

# /var/tmp, not /tmp: Codex will not create its sandbox helper with CODEX_HOME
# under the temp dir. Not inside the repo: both tools would load the maintainer
# AGENTS.md from up-tree.
new_sandbox() {
  SCRATCH="$(mktemp -d -p /var/tmp "$1.XXXXXX")"
  FAKE_HOME="${SCRATCH}/home"; mkdir -p "${FAKE_HOME}" "${SCRATCH}/logs"
  TOOL_PATH="$(dirname "$(command -v claude)"):$(dirname "$(command -v codex)"):$(dirname "$(command -v apptainer)"):/usr/local/bin:/usr/bin:/bin"
  ISO=(env -i HOME="${FAKE_HOME}" PATH="${TOOL_PATH}" USER="${USER}" LOGNAME="${USER}"
       LANG=C.UTF-8 TERM="${TERM:-xterm-256color}" TMPDIR="${SCRATCH}/tmp")
  mkdir -p "${SCRATCH}/tmp"
  trap on_exit EXIT
}
iso() { "${ISO[@]}" "$@"; }

kill_sandbox_procs() {
  local i
  pgrep -f "^$1/home/" | xargs -r kill 2>/dev/null || true
  for (( i = 0; i < 5; i++ )); do pgrep -f "^$1/home/" >/dev/null || return 0; sleep 1; done
  pgrep -f "^$1/home/" | xargs -r kill -9 2>/dev/null || true
}
on_exit() {
  local rc=$?
  kill_sandbox_procs "${SCRATCH}"
  if [[ ${rc} -ne 0 || -n "${EPIC_TEST_KEEP:-}" ]]; then
    printf '\n[test] sandbox kept: %s\n' "${SCRATCH}" >&2
  else
    rm -rf "${SCRATCH}"
  fi
}

# Only this plugin's lines and data dir: the tools rewrite their state files on
# their own, which says nothing about the test leaking.
state_sum() {
  local f
  for f in "${HOME}/.claude/plugins/installed_plugins.json" "${HOME}/.claude/plugins/known_marketplaces.json" \
           "${HOME}/.codex/config.toml"; do
    [[ -f "${f}" ]] && echo "${f}: $(grep -i 'epic-helper' "${f}" | sha256sum)" || echo "absent ${f}"
  done
  for f in "${HOME}/.claude" "${HOME}/.codex"; do
    echo "${f} data: $(find "${f}/plugins/data/epic-helper-epic-helper" -printf '%p %s\n' 2>/dev/null | sort | sha256sum)"
  done
}

# Tracked + untracked-not-ignored files of the working tree, so uncommitted
# changes are tested and gitignored ones (BUILD_LOG.md, study/) are not shipped.
plugin_copy() {
  PLUGIN_COPY="${SCRATCH}/plugin"; mkdir -p "${PLUGIN_COPY}"
  ( cd "$1" && git ls-files -co --exclude-standard --deduplicate | while IFS= read -r f; do
      [[ -e "${f}" || -L "${f}" ]] && cp -P --parents "${f}" "${PLUGIN_COPY}/"; done )
  [[ -x "${PLUGIN_COPY}/scripts/epic-run" ]] || fail "plugin copy lacks scripts/epic-run"
  COPY_FILES="$(find "${PLUGIN_COPY}" -type f | wc -l)"
  pass "plugin copy from the working tree (${COPY_FILES} files)"
}

declare -A WRAPPER VAR
VAR[claude]="CLAUDECODE=1"
VAR[codex]="CODEX_THREAD_ID=epic-test"
install_plugin() {
  local src="$1" t
  iso claude plugin marketplace add "${src}" > "${SCRATCH}/logs/install-claude.log" 2>&1 \
    && iso claude plugin install epic-helper@epic-helper --scope user >> "${SCRATCH}/logs/install-claude.log" 2>&1 \
    || fail "Claude Code plugin install failed; see ${SCRATCH}/logs/install-claude.log"
  iso codex plugin marketplace add "${src}" > "${SCRATCH}/logs/install-codex.log" 2>&1 \
    && iso codex plugin add epic-helper@epic-helper >> "${SCRATCH}/logs/install-codex.log" 2>&1 \
    || fail "Codex plugin install failed; see ${SCRATCH}/logs/install-codex.log"
  for t in claude codex; do
    WRAPPER[$t]="$(ls -d "${FAKE_HOME}/.${t}"/plugins/cache/*/epic-helper/*/scripts/epic-run 2>/dev/null \
      | awk -F/ '{print $(NF-2) "\t" $0}' | sort -V | tail -1 | cut -f2 || true)"
    [[ -n "${WRAPPER[$t]}" && -x "${WRAPPER[$t]}" ]] \
      || fail "${t}: no installed wrapper under ${FAKE_HOME}/.${t}/plugins/cache (the workspace launcher glob)"
  done
  pass "installed from ${src} into clean Claude Code and Codex"
}
