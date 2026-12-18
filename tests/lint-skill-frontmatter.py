#!/usr/bin/env python3
"""Lint every SKILL.md: strict-YAML frontmatter (Codex rejects a skill whose
frontmatter fails yaml.safe_load, silently), name/description present,
description <= 1024 chars, and no shell positional parameter ($ + digit) or
${CLAUDE_PLUGIN_ROOT:...} form in the body (Claude Code substitutes those).
Requires PyYAML."""
import pathlib
import re
import sys

try:
    import yaml
except ImportError:
    print("FAIL: PyYAML not installed (pip install pyyaml)", file=sys.stderr)
    sys.exit(2)

FRONTMATTER = re.compile(r"^---\n(.*?)\n---\n", re.DOTALL)
POSITIONAL = re.compile(r"\$[0-9]")
PLUGIN_ROOT_EXPANSION = re.compile(r"\$\{CLAUDE_PLUGIN_ROOT[:#%/]")


def check(path):
    text = path.read_text()
    m = FRONTMATTER.match(text)
    if not m:
        return [f"{path}: no frontmatter block"]
    try:
        data = yaml.safe_load(m.group(1))
    except yaml.YAMLError as e:
        return [f"{path}: invalid YAML frontmatter: {e}"]
    if not isinstance(data, dict):
        return [f"{path}: frontmatter is not a mapping"]
    errors = []
    for key in ("name", "description"):
        if not isinstance(data.get(key), str) or not data[key].strip():
            errors.append(f"{path}: `{key}` missing or empty")
    if isinstance(data.get("description"), str) and len(data["description"]) > 1024:
        errors.append(f"{path}: description is {len(data['description'])} chars (limit 1024)")
    first = text[:m.end()].count("\n") + 1
    for n, line in enumerate(text[m.end():].splitlines(), start=first):
        if POSITIONAL.search(line):
            errors.append(f"{path}:{n}: shell positional parameter")
        if PLUGIN_ROOT_EXPANSION.search(line):
            errors.append(f"{path}:{n}: use plain ${{CLAUDE_PLUGIN_ROOT}}")
    return errors


def main():
    root = pathlib.Path(__file__).resolve().parent.parent
    skills = sorted(p for p in root.glob("skills/**/SKILL.md"))
    errors = []
    for p in skills:
        e = check(p)
        print(f"[{'FAIL' if e else 'ok'}]   {p.relative_to(root)}")
        errors += e
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
