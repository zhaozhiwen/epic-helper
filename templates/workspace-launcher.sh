#!/usr/bin/env bash
# Workspace launcher: `epic-run init` copies this file to <workspace>/scripts/epic-run.
# Each call runs the newest installed epic-helper wrapper, so a plugin update needs
# no change in the workspace. Do not edit; `init` rewrites it.
set -euo pipefail

claude_glob="${CLAUDE_CONFIG_DIR:-${HOME}/.claude}/plugins/cache/*/epic-helper/*/scripts/epic-run"
codex_glob="${CODEX_HOME:-${HOME}/.codex}/plugins/cache/*/epic-helper/*/scripts/epic-run"
if [[ -n "${CODEX_THREAD_ID:-}${CODEX_CI:-}" && -z "${CLAUDECODE:-}" ]]; then
  globs=("${codex_glob}" "${claude_glob}")
else
  globs=("${claude_glob}" "${codex_glob}")
fi

for g in "${globs[@]}"; do
  # shellcheck disable=SC2086  # the glob must expand
  w="$(ls -d ${g} 2>/dev/null | awk -F/ '{print $(NF-2) "\t" $0}' | sort -V | tail -1 | cut -f2 || true)"
  [[ -n "${w}" && -x "${w}" ]] && exec "${w}" "$@"
done

printf '[epic-run] error: no installed epic-helper wrapper found in\n  %s\n  %s\nInstall the plugin in Claude Code or Codex.\n' \
  "${globs[0]}" "${globs[1]}" >&2
exit 1
