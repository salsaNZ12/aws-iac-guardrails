"""Builds the scorecard page: a static site that shows what this repository's checks say about its
own modules, from the files in the repository. It reads facts, it does not decide anything: the
checks that block a merge are the CI jobs, not this page.

    python scripts/scorecard.py --out site

Run it with the virtual environment's Python, which has Checkov (requirements-dev.txt):
    .\\.venv\\Scripts\\python scripts\\scorecard.py --out site     (Windows)
    .venv/bin/python scripts/scorecard.py --out site             (Linux, CI)

It writes site/index.html and site/scorecard.json. It needs no AWS account and no internet access.
It uses only the Python standard library, plus Checkov through `python -m checkov.main`.
See docs/adr/0015-scorecard-page.md.
"""

import argparse
import datetime
import html
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BASELINE = ROOT / "policies" / "checkov" / "baseline.yaml"
EXCEPTIONS = ROOT / "policies" / "exceptions.json"
WARN_DAYS = 14  # the same warning window as scripts/exceptions.ps1


def read_baseline():
    """The checks of the baseline, in file order: (id, description, group)."""
    checks = []
    group = ""
    in_check = False
    for line in BASELINE.read_text(encoding="utf-8").splitlines():
        if re.match(r"^check:\s*$", line):
            in_check = True
            continue
        if not in_check:
            continue
        m = re.match(r"^\s*-\s+(CKV2?_[A-Z0-9]+_\d+)\s*(?:#\s*(.*))?$", line)
        if m:
            checks.append((m.group(1), (m.group(2) or "").strip(), group))
            continue
        m = re.match(r"^\s*#\s+(.+?)\s*$", line)
        if m:
            group = m.group(1)
    if not checks:
        raise RuntimeError("no checks found in " + str(BASELINE))
    return checks


def run_checkov(directory):
    """Runs the baseline on one folder. Returns (passed, failed) as lists of (check_id, resource)."""
    env = dict(os.environ, BC_SKIP_MAPPING="TRUE")
    with tempfile.TemporaryDirectory() as out:
        cmd = [
            sys.executable, "-m", "checkov.main", "-d", str(directory),
            "--config-file", str(BASELINE), "--skip-download",
            "-o", "json", "--output-file-path", out,
        ]
        subprocess.run(cmd, cwd=ROOT, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        result_file = Path(out) / "results_json.json"
        if not result_file.exists():
            raise RuntimeError("Checkov wrote no result file for " + str(directory))
        data = json.loads(result_file.read_text(encoding="utf-8"))
    if isinstance(data, list):
        data = data[0]
    # A folder where no baseline check applies gives a summary only, with no "results".
    results = data.get("results", {})
    passed = [(c["check_id"], c["resource"]) for c in results.get("passed_checks", [])]
    failed = [(c["check_id"], c["resource"]) for c in results.get("failed_checks", [])]
    return passed, failed


def module_names():
    return sorted(p.name for p in (ROOT / "modules").iterdir() if p.is_dir())


def declared_tests(module):
    """Number of `run` blocks in the module's test files. Declared, not executed."""
    total = 0
    for f in (ROOT / "modules" / module / "tests").glob("*.tftest.hcl"):
        total += len(re.findall(r'^\s*run\s+"', f.read_text(encoding="utf-8"), flags=re.M))
    return total


def read_exceptions(today):
    doc = json.loads(EXCEPTIONS.read_text(encoding="utf-8"))
    rows = []
    for e in doc.get("exceptions", []):
        expires = datetime.date.fromisoformat(e["expires"])
        days = (expires - today).days
        state = "expired" if days < 0 else ("expiring soon" if days <= WARN_DAYS else "active")
        rows.append({
            "id": e["id"], "tool": e["tool"], "rule": e["rule"], "resource": e["resource"],
            "owner": e["owner"], "risk": e["risk"], "expires": e["expires"],
            "days_left": days, "state": state,
        })
    return rows


def read_locks():
    rows = []
    for lock in sorted((ROOT / "examples").rglob(".terraform.lock.hcl")):
        if ".terraform" in lock.parent.parts:
            continue
        text = lock.read_text(encoding="utf-8")
        version = re.search(r'^\s*version\s*=\s*"([^"]+)"', text, flags=re.M)
        constraint = re.search(r'^\s*constraints\s*=\s*"([^"]+)"', text, flags=re.M)
        rows.append({
            "environment": lock.parent.relative_to(ROOT).as_posix(),
            "provider": "hashicorp/aws",
            "version": version.group(1) if version else "?",
            "constraint": constraint.group(1) if constraint else "?",
            "platform_hashes": len(re.findall(r'"h1:', text)),
        })
    return rows


def release_version():
    m = re.search(r"^## \[(\d+\.\d+\.\d+)\]", (ROOT / "CHANGELOG.md").read_text(encoding="utf-8"), flags=re.M)
    return m.group(1) if m else None


def collect():
    today = datetime.datetime.now(datetime.timezone.utc).date()
    baseline = read_baseline()
    modules = []
    for name in module_names():
        passed, failed = run_checkov(ROOT / "modules" / name)
        cells = {}
        for cid, _desc, _group in baseline:
            p = sum(1 for c, _r in passed if c == cid)
            f = sum(1 for c, _r in failed if c == cid)
            cells[cid] = {"passed": p, "failed": f}
        modules.append({
            "name": name, "passed": len(passed), "failed": len(failed),
            "cells": cells, "tests_declared": declared_tests(name),
        })

    passed, failed = run_checkov(ROOT / "examples" / "dummy-env")
    environment = {"name": "examples/dummy-env", "passed": len(passed), "failed": len(failed),
                   "failed_checks": sorted({"%s %s" % x for x in failed})}

    violations = []
    for d in sorted((ROOT / "examples" / "violations").iterdir()):
        if not d.is_dir():
            continue
        expected_file = d / "expected-checks.txt"
        if expected_file.exists():
            expected = [x.strip() for x in expected_file.read_text(encoding="utf-8").splitlines() if x.strip()]
            _p, f = run_checkov(d)
            found = {c for c, _r in f}
            missing = [c for c in expected if c not in found]
            violations.append({"name": d.name, "tool": "Checkov", "expected": expected,
                               "status": "rejected" if not missing else "not rejected", "missing": missing})
        elif (d / "expected-messages.txt").exists():
            violations.append({"name": d.name, "tool": "Conftest (plan)", "expected": ["Owner tag rule"],
                               "status": "checked in the plan check job", "missing": []})

    repo = os.environ.get("GITHUB_REPOSITORY", "")
    sha = os.environ.get("GITHUB_SHA", "")
    return {
        "generated": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M UTC"),
        "repository": repo, "commit": sha, "release": release_version(),
        "adr_count": len(list((ROOT / "docs" / "adr").glob("*.md"))),
        "baseline": [{"id": c, "description": d, "group": g} for c, d, g in baseline],
        "modules": modules, "environment": environment, "violations": violations,
        "exceptions": read_exceptions(today), "locks": read_locks(),
    }


STYLE = """
:root {
  --bg: #f7f8fa; --panel: #ffffff; --text: #1b1f24; --muted: #5a6572; --line: #d9dee5;
  --pass-bg: #dff3e4; --pass-fg: #14532d; --fail-bg: #fbdcdc; --fail-fg: #7f1d1d;
  --na-bg: #eceff3; --na-fg: #4b5563; --warn-bg: #fdf0c8; --warn-fg: #6b4e00; --accent: #1d4ed8;
}
@media (prefers-color-scheme: dark) {
  :root:not([data-theme="light"]) {
    --bg: #12151a; --panel: #1a1f26; --text: #e6e9ee; --muted: #9aa5b3; --line: #2b323c;
    --pass-bg: #163a24; --pass-fg: #a6e3b8; --fail-bg: #4a1d1d; --fail-fg: #f5b5b5;
    --na-bg: #262c35; --na-fg: #aab3bf; --warn-bg: #46380f; --warn-fg: #f3d98a; --accent: #8ab4ff;
  }
}
* { box-sizing: border-box; }
body { margin: 0; background: var(--bg); color: var(--text);
  font: 16px/1.5 system-ui, -apple-system, "Segoe UI", Roboto, sans-serif; }
main { max-width: 980px; margin: 0 auto; padding: 24px 16px 64px; }
h1 { font-size: 1.6rem; margin: 0 0 4px; }
h2 { font-size: 1.15rem; margin: 36px 0 4px; }
p.lead, p.note { color: var(--muted); margin: 4px 0 12px; max-width: 70ch; }
p.note { font-size: .9rem; }
a { color: var(--accent); }
.meta { color: var(--muted); font-size: .9rem; margin: 0 0 20px; }
.cards { display: grid; grid-template-columns: repeat(auto-fit, minmax(150px, 1fr)); gap: 12px; margin: 16px 0 8px; }
.card { background: var(--panel); border: 1px solid var(--line); border-radius: 8px; padding: 12px 14px; }
.card b { display: block; font-size: 1.5rem; line-height: 1.2; }
.card span { color: var(--muted); font-size: .85rem; }
.wrap { overflow-x: auto; background: var(--panel); border: 1px solid var(--line); border-radius: 8px; }
table { border-collapse: collapse; width: 100%; font-size: .92rem; }
th, td { text-align: left; padding: 8px 12px; border-bottom: 1px solid var(--line); vertical-align: top; }
tr:last-child td { border-bottom: 0; }
th { font-weight: 600; white-space: nowrap; }
td.c, th.c { text-align: center; }
code { font: .88em ui-monospace, SFMono-Regular, Consolas, monospace; }
.tag { display: inline-block; padding: 1px 8px; border-radius: 10px; font-size: .82rem; white-space: nowrap; }
.pass { background: var(--pass-bg); color: var(--pass-fg); }
.fail { background: var(--fail-bg); color: var(--fail-fg); }
.na { background: var(--na-bg); color: var(--na-fg); }
.warn { background: var(--warn-bg); color: var(--warn-fg); }
.desc { color: var(--muted); display: block; font-size: .85rem; }
.empty { padding: 14px 16px; color: var(--muted); }
footer { margin-top: 40px; color: var(--muted); font-size: .85rem; }
"""


def e(text):
    return html.escape(str(text), quote=True)


def tag(css, text):
    return '<span class="tag %s">%s</span>' % (css, e(text))


def cell(c):
    if c["failed"]:
        return tag("fail", "fail" if c["failed"] == 1 else "fail x%d" % c["failed"])
    if c["passed"]:
        return tag("pass", "pass" if c["passed"] == 1 else "pass x%d" % c["passed"])
    return tag("na", "n/a")


def render(d):
    modules = d["modules"]
    total_fail = sum(m["failed"] for m in modules)
    exc = d["exceptions"]
    soon = [x for x in exc if x["state"] != "active"]
    env = d["environment"]
    bad_violations = [v for v in d["violations"] if v["status"] == "not rejected"]

    out = []
    out.append('<!doctype html>\n<html lang="en">\n<head>\n<meta charset="utf-8">')
    out.append('<meta name="viewport" content="width=device-width, initial-scale=1">')
    out.append("<title>Guardrails scorecard</title>")
    out.append("<style>%s</style>\n</head>\n<body>\n<main>" % STYLE)
    out.append("<h1>Guardrails scorecard</h1>")
    out.append('<p class="lead">What the policy checks of <code>aws-iac-guardrails</code> say about its own '
               "modules. Every number comes from the files in the repository, read when this page was built.</p>")
    meta = ["Built " + d["generated"]]
    if d["release"]:
        meta.append("latest changelog release " + d["release"])
    if d["commit"]:
        short = d["commit"][:7]
        if d["repository"]:
            meta.append('commit <a href="https://github.com/%s/commit/%s"><code>%s</code></a>'
                        % (e(d["repository"]), e(d["commit"]), e(short)))
        else:
            meta.append("commit <code>%s</code>" % e(short))
    out.append('<p class="meta">%s</p>' % " | ".join(m if "<a " in m else e(m) for m in meta))

    out.append('<div class="cards">')
    out.append('<div class="card"><b>%d</b><span>modules</span></div>' % len(modules))
    out.append('<div class="card"><b>%d</b><span>baseline checks</span></div>' % len(d["baseline"]))
    out.append('<div class="card"><b>%d</b><span>failed on modules</span></div>' % total_fail)
    out.append('<div class="card"><b>%d</b><span>policy exceptions</span></div>' % len(exc))
    out.append('<div class="card"><b>%d</b><span>decision records</span></div>' % d["adr_count"])
    out.append("</div>")

    out.append("<h2>Modules against the Checkov baseline</h2>")
    out.append('<p class="note">Each module is scanned on its own. <b>n/a</b> means the module has no resource '
               "that the check applies to. A count such as x3 is the number of resources the check ran on.</p>")
    out.append('<div class="wrap"><table><thead><tr><th>Check</th>')
    for m in modules:
        out.append('<th class="c"><code>%s</code></th>' % e(m["name"]))
    out.append("</tr></thead><tbody>")
    for chk in d["baseline"]:
        out.append("<tr><td><code>%s</code><span class=\"desc\">%s</span></td>" % (e(chk["id"]), e(chk["description"])))
        for m in modules:
            out.append('<td class="c">%s</td>' % cell(m["cells"][chk["id"]]))
        out.append("</tr>")
    out.append('<tr><th>Result</th>')
    for m in modules:
        if m["failed"]:
            out.append('<td class="c">%s</td>' % tag("fail", "%d passed, %d failed" % (m["passed"], m["failed"])))
        elif m["passed"]:
            out.append('<td class="c">%s</td>' % tag("pass", "%d passed, 0 failed" % m["passed"]))
        else:
            out.append('<td class="c">%s</td>' % tag("na", "no check applies"))
    out.append("</tr></tbody></table></div>")

    out.append("<h2>Environments</h2>")
    out.append('<p class="note"><code>%s</code> must pass every baseline check. Each example in '
               "<code>examples/violations</code> is wrong on purpose and must be rejected.</p>" % e(env["name"]))
    out.append('<div class="wrap"><table><thead><tr><th>Environment</th><th>Checked by</th>'
               "<th>Expected</th><th>Result</th></tr></thead><tbody>")
    css = "fail" if env["failed"] else "pass"
    out.append("<tr><td><code>%s</code></td><td>Checkov</td><td>no failed check</td><td>%s</td></tr>"
               % (e(env["name"]), tag(css, "%d passed, %d failed" % (env["passed"], env["failed"]))))
    for v in d["violations"]:
        css = {"rejected": "pass", "not rejected": "fail"}.get(v["status"], "na")
        out.append("<tr><td><code>examples/violations/%s</code></td><td>%s</td><td>%s</td><td>%s</td></tr>"
                   % (e(v["name"]), e(v["tool"]), e(", ".join(v["expected"])), tag(css, v["status"])))
    out.append("</tbody></table></div>")

    out.append("<h2>Policy exceptions</h2>")
    out.append('<p class="note">An exception covers one rule on one resource, has an owner, and ends within 90 days '
               "(ADR-0007). CI fails when one expires or is no longer needed.</p>")
    if not exc:
        out.append('<div class="wrap"><div class="empty">No active exceptions.</div></div>')
    else:
        out.append('<div class="wrap"><table><thead><tr><th>Id</th><th>Rule</th><th>Resource</th><th>Owner</th>'
                   "<th>Risk</th><th>Expires</th><th>State</th></tr></thead><tbody>")
        for x in exc:
            css = "pass" if x["state"] == "active" else ("fail" if x["state"] == "expired" else "warn")
            out.append("<tr><td><code>%s</code></td><td>%s <code>%s</code></td><td><code>%s</code></td><td>%s</td>"
                       "<td>%s</td><td>%s (%d days)</td><td>%s</td></tr>"
                       % (e(x["id"]), e(x["tool"]), e(x["rule"]), e(x["resource"]), e(x["owner"]), e(x["risk"]),
                          e(x["expires"]), x["days_left"], tag(css, x["state"])))
        out.append("</tbody></table></div>")

    out.append("<h2>Tests and provider versions</h2>")
    out.append('<p class="note">Tests are counted from the test files (declared), not run by this page: the '
               "results are in the <code>Terraform validate</code> CI job. Provider versions come from the "
               "committed lock files (ADR-0013). Modules are not locked on purpose.</p>")
    out.append('<div class="wrap"><table><thead><tr><th>Module</th><th class="c">Tests declared</th></tr></thead><tbody>')
    for m in modules:
        out.append('<tr><td><code>%s</code></td><td class="c">%d</td></tr>' % (e(m["name"]), m["tests_declared"]))
    out.append("</tbody></table></div>")
    out.append('<div class="wrap" style="margin-top:12px"><table><thead><tr><th>Environment</th><th>Provider</th>'
               '<th>Locked version</th><th>Constraint</th><th class="c">Platform hashes</th></tr></thead><tbody>')
    for lk in d["locks"]:
        out.append('<tr><td><code>%s</code></td><td><code>%s</code></td><td>%s</td><td><code>%s</code></td>'
                   '<td class="c">%d</td></tr>' % (e(lk["environment"]), e(lk["provider"]), e(lk["version"]),
                                                    e(lk["constraint"]), lk["platform_hashes"]))
    out.append("</tbody></table></div>")

    out.append("<h2>What this page does not show</h2>")
    out.append('<p class="note">The Owner tag rule (Conftest) judges a Terraform plan, which needs Terraform and '
               "Docker, so it is not on this page: its result is the <code>Conftest plan check</code> job. Test "
               "results, lint findings and the secret scan are CI jobs too. None of these results come from an "
               "AWS account (the one trial on AWS is in ADR-0021). This page reports; the CI jobs decide whether "
               "a change can merge.</p>")
    problems = []
    if env["failed"]:
        problems.append("dummy-env fails a baseline check")
    if bad_violations:
        problems.append("a violation example is not rejected")
    if soon:
        problems.append("%d exception(s) expired or expiring" % len(soon))
    out.append("<footer>%s Generated by <code>scripts/scorecard.py</code> (ADR-0015).</footer>"
               % (("Needs attention: " + "; ".join(problems) + ". ") if problems else ""))
    out.append("</main>\n</body>\n</html>\n")
    return "\n".join(out)


def main():
    parser = argparse.ArgumentParser(description="Builds the scorecard page.")
    parser.add_argument("--out", default="site", help="output folder (default: site)")
    args = parser.parse_args()

    data = collect()
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    (out / "index.html").write_text(render(data), encoding="utf-8", newline="\n")
    (out / "scorecard.json").write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8", newline="\n")
    print("Scorecard written to %s (%d modules, %d baseline checks)." % (out, len(data["modules"]), len(data["baseline"])))
    return 0


if __name__ == "__main__":
    sys.exit(main())
