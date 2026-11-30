"""scripts/version.py: automatic versioning, tested in throw-away git repositories."""
import importlib.util
import shutil
import subprocess
from pathlib import Path

import pytest

REPO = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("version_tool", REPO / "scripts" / "version.py")
vt = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vt)


def git(root, *args):
    subprocess.run(["git", *args], cwd=root, check=True, capture_output=True,
                   env={"GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@t", "GIT_COMMITTER_NAME": "t",
                        "GIT_COMMITTER_EMAIL": "t@t", "HOME": str(root), "PATH": "/usr/bin:/bin"})


@pytest.fixture
def repo(tmp_path, monkeypatch):
    """A tiny copy of the project with the three version files, tagged v1.0.0."""
    (tmp_path / "web").mkdir()
    (tmp_path / "sql").mkdir()
    (tmp_path / "docs").mkdir()
    (tmp_path / "version.txt").write_text("1.0.0\n")
    (tmp_path / "web" / "_version.py").write_text('__version__ = "1.0.0"\n')
    shutil.copy(REPO / "sql" / "06_seed_reference.sql", tmp_path / "sql" / "06_seed_reference.sql")
    vt_set = (tmp_path / "sql" / "06_seed_reference.sql")
    vt_set.write_text(vt.SQL_RE.sub(lambda m: m.group(1) + "1.0.0" + m.group(3), vt_set.read_text()))
    (tmp_path / "CHANGELOG.md").write_text("# Changelog\n")
    for name, path in {"ROOT": tmp_path, "TXT": tmp_path / "version.txt", "PY": tmp_path / "web" / "_version.py",
                       "SQL": tmp_path / "sql" / "06_seed_reference.sql",
                       "CHANGELOG": tmp_path / "CHANGELOG.md"}.items():
        monkeypatch.setattr(vt, name, path)
    git(tmp_path, "init", "-q", "-b", "main")
    git(tmp_path, "add", ".")
    git(tmp_path, "commit", "-q", "-m", "initial")
    git(tmp_path, "tag", "v1.0.0")
    return tmp_path


def commit(root, path, message, content="x"):
    f = root / path
    f.parent.mkdir(parents=True, exist_ok=True)
    f.write_text(f.read_text() + content if f.exists() else content)
    git(root, "add", ".")
    git(root, "commit", "-q", "-m", message)


# ---------------------------------------------------------------------------
def test_semver_helpers():
    assert vt.compare("1.10.0", "1.9.9") == "gt" and vt.compare("2.0.0", "2.0.0") == "eq"
    assert vt.bumped("1.4.2", "patch") == "1.4.3"
    assert vt.bumped("1.4.2", "minor") == "1.5.0"
    assert vt.bumped("1.4.2", "major") == "2.0.0"
    with pytest.raises(SystemExit):
        vt.parse("1.2")


@pytest.mark.parametrize("messages,level", [
    (["fix: typo", "docs: guide"], "patch"),
    (["feat: export to PDF", "fix: x"], "minor"),
    (["feat(web): new screen"], "minor"),
    (["feat!: remove the old API"], "major"),
    (["fix: x\n\nBREAKING CHANGE: column renamed"], "major"),
    (["update prices [minor]"], "minor"),
    (["refactor everything [major]"], "major"),
])
def test_bump_level_from_commit_messages(messages, level):
    assert vt.level_from(messages) == level


@pytest.mark.parametrize("path,crucial", [
    ("sql/03_triggers.sql", True), ("sql/migrations/003_x.sql", True), ("web/app.py", True),
    ("web/static/app.js", True), ("web/templates/facture.html", True), ("docker/db/Dockerfile", True),
    ("scripts/backup.sh", True), ("deploy/docker-compose.yml", True), ("docker-compose.yml", True),
    ("version.txt", True), ("web/_version.py", True),
    ("README.md", False), ("docs/USER_GUIDE.md", False), ("sql/migrations/README.md", False),
    ("web/tests/test_auth.py", False), (".github/workflows/ci.yml", False), ("tests/test_sewing_city.sql", False),
])
def test_crucial_files(path, crucial):
    assert vt.is_crucial(path) is crucial


def test_no_release_without_a_crucial_change(repo):
    assert vt.plan()["release"] == "false"
    commit(repo, "README.md", "docs: better guide")
    commit(repo, "web/tests/test_x.py", "test: more tests")
    p = vt.plan()
    assert p["release"] == "false" and "no crucial file" in p["reason"]


def test_automatic_patch_minor_major(repo):
    commit(repo, "sql/03_triggers.sql", "fix: payment rounding")
    assert vt.plan()["version"] == "1.0.1"
    commit(repo, "web/app.py", "feat: invoice PDF")
    assert vt.plan()["version"] == "1.1.0"
    commit(repo, "web/app.py", "feat!: new login")
    p = vt.plan()
    assert p["version"] == "2.0.0" and p["tag"] == "v2.0.0" and p["reason"] == "automatic major bump"


def test_version_raised_by_hand_in_version_txt_or_version_py(repo):
    (repo / "version.txt").write_text("1.5.0\n")
    commit(repo, "sql/x.sql", "fix: x")
    p = vt.plan()
    assert p["version"] == "1.5.0" and "set in version.txt" in p["reason"]
    (repo / "web" / "_version.py").write_text('__version__ = "1.6.0"\n')       # the higher one wins
    assert vt.plan()["version"] == "1.6.0"


def test_version_lower_than_the_last_release_is_refused(repo):
    git(repo, "tag", "v1.2.0")
    commit(repo, "sql/x.sql", "fix: x")
    with pytest.raises(SystemExit, match="lower than the last release"):
        vt.plan()


def test_forced_level_and_force_flag(repo):
    commit(repo, "README.md", "docs: x")
    assert vt.plan(force=True, level="minor")["version"] == "1.1.0"


def test_first_release_uses_the_version_file(repo):
    git(repo, "tag", "-d", "v1.0.0")
    p = vt.plan()
    assert p["release"] == "true" and p["version"] == "1.0.0" and p["reason"] == "first release"


def test_set_writes_the_three_files_and_check(repo, capsys):
    vt.set_version("3.2.1")
    assert vt.read_versions() == {"version.txt": "3.2.1", "web/_version.py": "3.2.1", "sql/06_seed_reference.sql": "3.2.1"}
    assert vt.main(["check"]) == 0
    (repo / "version.txt").write_text("3.2.2\n")
    assert vt.main(["check"]) == 1


def test_changelog_groups_the_commits(repo):
    commit(repo, "web/app.py", "feat: printable invoices")
    commit(repo, "sql/x.sql", "fix: stock check")
    commit(repo, "web/app.py", "chore(release): v9.9.9 [skip ci]")   # release commits are ignored
    notes = vt.changelog("1.1.0", "v1.0.0", notes_file=repo / "notes.md")
    assert "## 1.1.0" in notes and "### Features\n\n- printable invoices" in notes
    assert "### Bug fixes\n\n- stock check" in notes and "9.9.9" not in notes
    text = (repo / "CHANGELOG.md").read_text()
    assert text.startswith("# Changelog\n\n## 1.1.0")
    vt.changelog("1.1.1", "v1.0.0")
    assert (repo / "CHANGELOG.md").read_text().index("## 1.1.1") < (repo / "CHANGELOG.md").read_text().index("## 1.1.0")
