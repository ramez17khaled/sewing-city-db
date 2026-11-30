#!/usr/bin/env python3
"""
Sewing City - version tool (used by the release workflow, usable by hand).

The product version lives in three places that must always be equal:
    version.txt                       1.4.2
    web/_version.py                   __version__ = "1.4.2"
    sql/06_seed_reference.sql         INSERT INTO version_schema ... VALUES ('1.4.2', 'INSTALL');

Commands
    current                 the version to release: the HIGHER of version.txt and
                            web/_version.py (edit either one to choose a version)
    check                   exit 1 if the three files disagree
    set X.Y.Z               write X.Y.Z into the three files
    bump {major,minor,patch} [VERSION]   print the bumped version
    compare A B             print gt, eq or lt
    level                   read commit messages on stdin, print major/minor/patch
    crucial [FILE...]       read changed paths (stdin or args), print the crucial ones
    plan [--level L] [--force]
                            decide the next release from git history and print
                            key=value lines (for $GITHUB_OUTPUT)
    changelog VERSION SINCE_TAG [--notes FILE]
                            write the release notes and prepend them to CHANGELOG.md
"""
import argparse
import datetime
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TXT = ROOT / "version.txt"
PY = ROOT / "web" / "_version.py"
SQL = ROOT / "sql" / "06_seed_reference.sql"
CHANGELOG = ROOT / "CHANGELOG.md"

SEMVER = re.compile(r"^(\d+)\.(\d+)\.(\d+)$")
PY_RE = re.compile(r'__version__\s*=\s*"([^"]+)"')
SQL_RE = re.compile(r"(INSERT INTO version_schema \(version, type_operation\) VALUES \(')([^']+)(', 'INSTALL'\);)")

# A change to one of these makes a new release (documentation and tests do not)
CRUCIAL_PREFIXES = ("sql/", "web/", "docker/", "scripts/", "deploy/")
CRUCIAL_FILES = ("docker-compose.yml", "version.txt")
NOT_CRUCIAL_PREFIXES = ("web/tests/",)
NOT_CRUCIAL_SUFFIXES = (".md",)
RELEASE_COMMIT = "chore(release):"


# ---------------------------------------------------------------------------
# Versions
# ---------------------------------------------------------------------------
def parse(version):
    m = SEMVER.match(version.strip())
    if not m:
        raise SystemExit(f"invalid version '{version}' (expected MAJOR.MINOR.PATCH, e.g. 1.4.2)")
    return tuple(int(x) for x in m.groups())


def compare(a, b):
    pa, pb = parse(a), parse(b)
    return "gt" if pa > pb else "lt" if pa < pb else "eq"


def bumped(version, level):
    major, minor, patch = parse(version)
    if level == "major":
        return f"{major + 1}.0.0"
    if level == "minor":
        return f"{major}.{minor + 1}.0"
    if level == "patch":
        return f"{major}.{minor}.{patch + 1}"
    raise SystemExit(f"unknown level '{level}'")


def read_versions():
    txt = TXT.read_text().strip()
    py = PY_RE.search(PY.read_text())
    sql = SQL_RE.search(SQL.read_text())
    return {"version.txt": txt, "web/_version.py": py.group(1) if py else None,
            "sql/06_seed_reference.sql": sql.group(2) if sql else None}


def current():
    v = read_versions()
    txt, py = v["version.txt"], v["web/_version.py"]
    return txt if compare(txt, py) != "lt" else py


def set_version(version):
    parse(version)
    TXT.write_text(version + "\n")
    PY.write_text(PY_RE.sub(f'__version__ = "{version}"', PY.read_text(), count=1))
    sql = SQL.read_text()
    if not SQL_RE.search(sql):
        raise SystemExit("version line not found in sql/06_seed_reference.sql")
    SQL.write_text(SQL_RE.sub(lambda m: m.group(1) + version + m.group(3), sql, count=1))


# ---------------------------------------------------------------------------
# Git history
# ---------------------------------------------------------------------------
def git(*args):
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=True).stdout


def last_tag():
    tags = [t for t in git("tag", "--list", "v*").split() if SEMVER.match(t[1:])]
    return max(tags, key=lambda t: parse(t[1:])) if tags else None


def commit_messages(since):
    rng = f"{since}..HEAD" if since else "HEAD"
    out = git("log", "--format=%B%x00", rng)
    return [m.strip() for m in out.split("\x00") if m.strip() and not m.strip().startswith(RELEASE_COMMIT)]


def changed_files(since):
    if not since:
        return git("ls-files").split()
    return git("diff", "--name-only", f"{since}..HEAD").split()


def is_crucial(path):
    if path.startswith(NOT_CRUCIAL_PREFIXES) or path.endswith(NOT_CRUCIAL_SUFFIXES):
        return False
    return path.startswith(CRUCIAL_PREFIXES) or path in CRUCIAL_FILES


def level_from(messages):
    """Conventional Commits: 'feat!:' / 'BREAKING CHANGE' -> major, 'feat:' -> minor,
    anything else -> patch. '[major]' / '[minor]' in a message also work."""
    text = "\n".join(messages)
    if re.search(r"^\w+(\([^)]*\))?!:", text, re.M) or "BREAKING CHANGE" in text or "[major]" in text:
        return "major"
    if re.search(r"^feat(\([^)]*\))?:", text, re.M) or "[minor]" in text:
        return "minor"
    return "patch"


def plan(level="auto", force=False):
    tag = last_tag()
    crucial = [f for f in changed_files(tag) if is_crucial(f)]
    result = {"last_tag": tag or "", "crucial_files": len(crucial)}
    if not crucial and not force:
        return {**result, "release": "false", "reason": "no crucial file changed since the last release"}

    cur = current()
    if not tag:
        version, reason = cur, "first release"
    else:
        last = tag[1:]
        cmp = compare(cur, last)
        if cmp == "gt":
            version, reason = cur, f"version {cur} set in version.txt / web/_version.py"
        elif cmp == "eq":
            chosen = level_from(commit_messages(tag)) if level == "auto" else level
            version, reason = bumped(cur, chosen), f"automatic {chosen} bump"
        else:
            raise SystemExit(f"version.txt / web/_version.py ({cur}) is lower than the last release ({last})")
    return {**result, "release": "true", "version": version, "tag": f"v{version}", "reason": reason}


# ---------------------------------------------------------------------------
# Release notes
# ---------------------------------------------------------------------------
def changelog(version, since, notes_file=None):
    groups = {"Breaking changes": [], "Features": [], "Bug fixes": [], "Security": [],
              "Database": [], "Other changes": []}
    for msg in commit_messages(since or None):
        subject = msg.splitlines()[0]
        if subject.startswith("Merge "):
            continue
        if re.match(r"^\w+(\([^)]*\))?!:", subject) or "BREAKING CHANGE" in msg:
            key = "Breaking changes"
        elif re.match(r"^feat(\([^)]*\))?:", subject):
            key = "Features"
        elif re.match(r"^fix(\([^)]*\))?:", subject):
            key = "Bug fixes"
        elif re.match(r"^security(\([^)]*\))?:", subject):
            key = "Security"
        elif re.match(r"^db(\([^)]*\))?:", subject):
            key = "Database"
        else:
            key = "Other changes"
        groups[key].append(re.sub(r"^\w+(\([^)]*\))?!?:\s*", "", subject))
    body = "\n".join(f"### {k}\n\n" + "\n".join(f"- {s}" for s in v) + "\n"
                     for k, v in groups.items() if v) or "- Maintenance release.\n"
    notes = f"## {version} ({datetime.date.today().isoformat()})\n\n{body}"
    if notes_file:
        Path(notes_file).write_text(body)
    old = CHANGELOG.read_text() if CHANGELOG.exists() else "# Changelog\n"
    head, _, rest = old.partition("\n## ")
    CHANGELOG.write_text(head.rstrip() + "\n\n" + notes + ("\n## " + rest if rest else ""))
    return notes


# ---------------------------------------------------------------------------
def main(argv):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("current")
    sub.add_parser("check")
    sub.add_parser("set").add_argument("version")
    b = sub.add_parser("bump")
    b.add_argument("level", choices=["major", "minor", "patch"])
    b.add_argument("version", nargs="?")
    c = sub.add_parser("compare")
    c.add_argument("a")
    c.add_argument("b")
    sub.add_parser("level")
    sub.add_parser("crucial").add_argument("files", nargs="*")
    pl = sub.add_parser("plan")
    pl.add_argument("--level", default="auto", choices=["auto", "major", "minor", "patch"])
    pl.add_argument("--force", action="store_true")
    ch = sub.add_parser("changelog")
    ch.add_argument("version")
    ch.add_argument("since", nargs="?", default="")
    ch.add_argument("--notes")
    a = p.parse_args(argv)

    if a.cmd == "current":
        print(current())
    elif a.cmd == "check":
        versions = read_versions()
        if len(set(versions.values())) != 1:
            print("Version files disagree:", file=sys.stderr)
            for f, v in versions.items():
                print(f"  {f}: {v}", file=sys.stderr)
            print("Fix with:  python3 scripts/version.py set X.Y.Z", file=sys.stderr)
            return 1
        print(f"OK: {versions['version.txt']}")
    elif a.cmd == "set":
        set_version(a.version)
        print(a.version)
    elif a.cmd == "bump":
        print(bumped(a.version or current(), a.level))
    elif a.cmd == "compare":
        print(compare(a.a, a.b))
    elif a.cmd == "level":
        print(level_from([m for m in sys.stdin.read().split("\n\n") if m.strip()]))
    elif a.cmd == "crucial":
        files = a.files or sys.stdin.read().split()
        print("\n".join(f for f in files if is_crucial(f)))
    elif a.cmd == "plan":
        for k, v in plan(a.level, a.force).items():
            print(f"{k}={v}")
    elif a.cmd == "changelog":
        print(changelog(a.version, a.since, a.notes))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
