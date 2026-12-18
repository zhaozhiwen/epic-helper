#!/usr/bin/env python3
"""epic-helper feedback drafts (host only, no container).

`epic-run feedback` calls this to write a GitHub issue draft about the plugin, with the
context scrubbed of private details, and `epic-run feedback --send` calls it to check a
draft for leaks and to build the issue link. Nothing here sends anything.
"""
import argparse
import datetime
import json
import os
import re
import socket
import sys
import urllib.parse

LOG_LINES = 20
MAX_ERRORS = 10
URL_MAX = 7500  # GitHub rejects issue links much longer than about 8 KB
EMAIL = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+")
HOME_DIR = re.compile(r"/(home|Users)/(?!<user>)[^/\s'\"]+")
IPV4 = re.compile(r"\b(?:\d{1,3}\.){3}\d{1,3}\b")


def private_words(workspace, plugin):
    """(text, replacement) pairs, longest first, for this host and user."""
    pairs = [(workspace, "<workspace>"), (plugin, "<plugin>"),
             (os.path.expanduser("~"), "~")]
    for h in {socket.gethostname(), socket.getfqdn()}:
        if h and h != "localhost":
            pairs.append((h, "<host>"))
            pairs.append((h.split(".")[0], "<host>"))
    pairs = [(t, r) for t, r in pairs if t and len(t) >= 3 and t != "/"]
    return sorted(set(pairs), key=lambda p: -len(p[0]))


def user_name():
    for k in ("USER", "LOGNAME"):
        if len(os.environ.get(k, "")) >= 3:
            return os.environ[k]
    return None


def scrub(text, workspace, plugin):
    for t, r in private_words(workspace, plugin):
        text = text.replace(t, r)
    text = HOME_DIR.sub(r"/\1/<user>", text)
    text = EMAIL.sub("<email>", text)
    text = IPV4.sub("<ip>", text)
    u = user_name()
    if u:
        text = re.sub(rf"\b{re.escape(u)}\b", "<user>", text)
    return text


def leaks(text, workspace, plugin):
    found = []
    for t, r in private_words(workspace, plugin):
        if t in text and r != "~":
            found.append(f"{r} ({t})")
    for rx, what in ((HOME_DIR, "a home path"), (EMAIL, "an email address"), (IPV4, "an IP address")):
        m = rx.search(text)
        if m:
            found.append(f"{what} ({m.group(0)})")
    u = user_name()
    if u and re.search(rf"\b{re.escape(u)}\b", text):
        found.append(f"the user name ({u})")
    return found


def run_context(run_dir):
    with open(os.path.join(run_dir, "config.json")) as f:
        cfg = json.load(f)
    lines = [f"### Run {cfg.get('run_id', os.path.basename(run_dir))}", "",
             f"- detector: {cfg.get('detector', {}).get('config')} ({cfg.get('detector', {}).get('version')}), "
             f"geometry {cfg.get('geometry', 'image')}",
             f"- events: {cfg.get('events')}, seed {cfg.get('seed')}", "",
             "| stage | status | exit | events | wall s | error lines |",
             "|---|---|---|---|---|---|"]
    stages = cfg.get("stages", [])
    def v(x):
        return "-" if x is None else x
    for s in stages:
        lines.append(f"| {s.get('name')} | {s.get('status')} | {v(s.get('exit_code'))} | {v(s.get('entries'))} "
                     f"| {v(s.get('wall_s'))} | {v(s.get('error_lines'))} |")
    # The stage to show: the first that failed, else the one with the most error lines.
    tools = [s for s in stages if s.get("command") and s.get("log")]
    bad = [s for s in tools if s.get("status") != "ok"]
    last = bad[0] if bad else max(tools, key=lambda s: s.get("error_lines") or 0, default=None)
    if last:
        lines += ["", f"Command of the {last['name']} stage:", "", "```",
                  " ".join(str(x) for x in last["command"]), "```"]
        log = os.path.join(run_dir, last["log"])
        if os.path.isfile(log):
            with open(log, errors="replace") as f:
                all_lines = f.readlines()
            errs = {}
            for line in all_lines:
                if "[error]" in line or " ERROR " in line:
                    key = re.sub(r"^[\d:.\s]*(\[e:\d+\]\s*)?", "", line.strip())[:200]
                    errs[key] = errs.get(key, 0) + 1
            if errs:
                lines += ["", f"Distinct error lines in {last['log']} (count):", "", "```"]
                lines += [f"{n:4d}  {k}" for k, n in list(errs.items())[:MAX_ERRORS]]
                lines += ["```"]
            if last.get("status") != "ok":
                tail = all_lines[-LOG_LINES:]
                lines += ["", f"Last {len(tail)} lines of {last['log']}:", "", "```",
                          "".join(tail).rstrip("\n"), "```"]
    return "\n".join(lines)


def cmd_draft(a):
    title = a.title.strip() or "Feedback from a session"
    slug = re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-")[:40] or "feedback"
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%d-%H%M%S")
    out_dir = os.path.join(a.workspace, "feedback")
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, f"{stamp}-{slug}.md")
    body = [
        "<!-- epic-helper feedback draft. Nothing has been sent. Fill in the three sections, show",
        "     the whole draft to the user, and send it only with their approval:",
        "     epic-run feedback --send <this file>. Delete the file to drop it. -->",
        f"# {title}", "",
        "## What the user asked", "", "<!-- one or two sentences; no unpublished physics details -->", "",
        "## What happened", "", "<!-- the failure, refusal, workaround or missing feature -->", "",
        "## What would have helped", "", "<!-- one or two sentences -->", "",
        "## Context (collected by `epic-run feedback`, scrubbed)", "",
        f"- plugin: epic-helper {a.version}",
        f"- agent: {a.agent}",
        f"- workspace tag: {a.tag}",
        f"- runtime: {a.runtime}",
        f"- host: {a.os}",
    ]
    if a.run_dir:
        body += ["", run_context(a.run_dir)]
    text = scrub("\n".join(body) + "\n", a.workspace, a.plugin)
    with open(path, "w") as f:
        f.write(text)
    print(path)


def cmd_check(a):
    with open(a.draft) as f:
        text = f.read()
    found = leaks(text, a.workspace, a.plugin)
    if re.search(r"<!-- (one or two sentences|the failure)", text):
        found.append("unfilled sections (the HTML comments are still there)")
    if found:
        print("the draft still contains: " + "; ".join(found), file=sys.stderr)
        sys.exit(1)
    m = re.search(r"^# (.+)$", text, re.M)
    if not m:
        print("the draft has no '# <title>' line", file=sys.stderr)
        sys.exit(1)
    body = re.sub(r"(?s)\A<!--.*?-->\n", "", text)
    body = re.sub(r"^# .+\n\n?", "", body, count=1, flags=re.M)
    if a.what == "title":
        print(m.group(1).strip())
    elif a.what == "body":
        sys.stdout.write(body)
    else:
        note = "\n\n(cut to fit a link; the full draft is in the workspace's feedback/ folder)\n"
        n, short = len(body), body
        while True:
            q = urllib.parse.urlencode({"template": "agent-feedback.md", "title": m.group(1).strip(), "body": short})
            url = f"https://github.com/{a.repo}/issues/new?{q}"
            if len(url) <= URL_MAX:
                break
            n = int(n * 0.8)
            short = body[:n] + note
        print(url)


def main():
    ap = argparse.ArgumentParser(prog="epic_feedback.py")
    sub = ap.add_subparsers(dest="cmd", required=True)
    d = sub.add_parser("draft")
    for k in ("workspace", "plugin", "version", "agent", "tag", "runtime", "os"):
        d.add_argument(f"--{k}", required=True)
    d.add_argument("--title", default="")
    d.add_argument("--run-dir")
    c = sub.add_parser("check")
    c.add_argument("--workspace", required=True)
    c.add_argument("--plugin", required=True)
    c.add_argument("--repo", required=True)
    c.add_argument("--what", choices=["title", "body", "url"], required=True)
    c.add_argument("draft")
    a = ap.parse_args()
    {"draft": cmd_draft, "check": cmd_check}[a.cmd](a)


if __name__ == "__main__":
    main()
