"""Release regressions. Run after Tools/ci.sh builds the CLI and examples."""
import csv
from fractions import Fraction as Q
import json
from math import isclose
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "SDK"))
from spanvyr import Project, ENGINE, decode_json

if not __debug__:
    raise SystemExit("Enable assertions.")
os.chdir(ROOT)
base = Path("Examples/Beam fixture.spanvyr")
fixed = Path("Build/CI/corrected.spanvyr")
gantry = Path("Examples/Adjustable gantry.spanvyr")


def cli(*args, status=0, native=False):
    env = dict(os.environ, SPANVYR_DISABLE_KERNEL="1") if native else os.environ
    run = subprocess.run([ENGINE, *args], env=env, capture_output=True, timeout=30)
    assert run.returncode == status, (args, run.returncode, run.stderr[:150])
    return run.stdout


def refused(action):
    try:
        action()
    except (ValueError, FileExistsError):
        return
    raise AssertionError("Input was unexpectedly accepted")


def safety(tmp):
    assert cli("--version").strip() == b"IKARUS SPANVYR 0.5.0"
    for version, path in enumerate([Path("Examples/Angle bracket.spanvyr"), base, gantry], 1):
        data = path.read_bytes()
        assert json.loads(data)["version"] == version
        prior, target = tmp / f"{version}.structura", tmp / f"{version}.spanvyr"
        prior.write_bytes(data)
        Project.open(prior).save(target)
        assert cli("validate", prior) == cli("validate", path) == cli("validate", target)
        assert prior.read_bytes() == data and target.stat().st_mode & 0o077 == 0
    print("PASS · legacy .structura formats 1, 2 and 3 preserve revisions and input bytes")
    saved = tmp / "saved"
    saved.write_bytes(base.read_bytes())
    linked, dangling = tmp / "link", tmp / "dangling"
    linked.symlink_to(saved)
    dangling.symlink_to(tmp / "missing")
    fifo = tmp / "fifo"
    os.mkfifo(fifo)
    huge = tmp / "huge"
    with huge.open("wb") as f:
        f.truncate(8 * 1024**2 + 1)
    for path in (linked, dangling, fifo, tmp, huge):
        cli("validate", path, status=2)
        refused(lambda: Project.open(path))
    design = Project.open(base)
    for path in (linked, dangling, fifo, tmp, saved):
        cli("build", base, "--output", path, status=2)
        refused(lambda: design.save(path))
        refused(lambda: design.export("obj", path))
    assert saved.read_bytes() == base.read_bytes() and not (tmp / "missing").exists()
    assert fifo.is_fifo() and linked.is_symlink() and dangling.is_symlink()
    print("PASS · SDK and CLI refuse links, dangling outputs, pipes, folders, oversized reads and replacement")
    bad = tmp / "invalid"
    leaf = json.dumps('["\\]' * 90).encode()
    nested = b"[" * 64 + leaf + b"]" * 64
    assert decode_json(nested) == json.loads(nested)
    refused(lambda: decode_json(b"[" + nested + b"]"))
    refused(lambda: decode_json(b'{"key":' + nested + b'}'))
    print("PASS · depth 64 accepted, depth 65 rejected, quoted delimiters ignored")
    for data in (b"", b"{", b'{"version":4}', b'{"version":1e999}',
                 b"["*5000 + b"]"*5000, base.read_bytes().replace(b'"version" : 2', b'"version" : 2,"version":1')):
        bad.write_bytes(data)
        cli("validate", bad, status=2)
        refused(lambda: Project.open(bad))
    for data in (b'{"a":1e999}', b'{"a":NaN}', '{"é":1,"e\\u0301":2}'.encode()):
        refused(lambda: decode_json(data))
    item = json.loads(base.read_bytes())
    item["parts"][0]["parameterCode"] = "import os"
    bad.write_text(json.dumps(item))
    cli("validate", bad, status=2)
    refused(lambda: Project.open(bad))
    assert cli("validate", base, native=True) == cli("validate", base)
    cli("validate", "Examples/Bearing plate - requires FreeCAD.spanvyr", native=True, status=2)
    cli("export", base, "--format", "step", "--output", tmp/"absent.step", native=True, status=2)
    assert not (tmp/"absent.step").exists()
    print("PASS · malformed, duplicate, excessive nesting, nonfinite, unsupported version and code refusal, kernel disabled")
    # A binary-exact 0.125 mm allowance puts the 240 mm beam exactly at its limit.
    item = json.loads(base.read_bytes())
    req = item["requirements"][2]
    assert req["metric"] == "length"
    req.update(expected=239.875)
    for allowance, expected in [(0.125, "PASS"), (0.12499, "FAIL")]:
        req.update(tolerance=allowance)
        bad.write_text(json.dumps(item))
        assert Project.open(bad).verify().results[2].status == expected
    print("PASS · inclusive dimensional tolerance at the limit and rejection immediately outside")


def comparison():
    before, after = Project.open(base), Project.open(fixed)
    result = after.diff(before)
    assert json.loads(cli("diff", fixed, "--against", base)) == result
    for name, project, count in [("before", before, 4), ("after", after, 5)]:
        state = result[name]
        assert state["revision"] == project.verify().revision
        assert sum(r["status"] == "PASS" for r in state["results"]) == count
    assert [x["name"] for x in result["components"]] == ["Test beam"]
    assert any("peak" in row for row in result["components"][0]["details"])
    assert before.diff(before)["components"] == []
    changed = Project.open(fixed)
    changed.part("Test beam").force_n = 12
    assert any("excluded" in row for row in changed.diff(before)["components"][0]["details"])
    original = Project.open(gantry)
    shop = original.configured(preset="Workshop")
    delta = shop.diff(original)
    assert delta["parametersChanged"] and {x["name"] for x in delta["components"]} == {"Front guide", "Rear guide"}
    assert isclose(delta["after"]["mass_kg"], delta["before"]["mass_kg"])
    assert [sum(r["status"] == "PASS" for r in delta[s]["results"]) for s in ("before","after")] == [3,4]
    cli("diff", fixed, status=2)
    print("PASS · CLI and SDK revision diffs, changed loads excluded, gantry 3/4 → 4/4 and fixture 4/5 → 5/5")


def independent():
    # Independent bill of nominal rectangular pieces in mm³, including both stands.
    stands = 2*(64*14*100 + 24*112*36 + 36*6*48 + 12*16*34 + 2*34*6*14)
    fittings = 2*36*22*6 + 12*42*12 + 28*12*2
    brass = 48*(16+14)*62 + 42*28*42
    inertia = Q(34 * 20**3, 12)
    with Path("Build/CI/Gantry/spans.csv").open() as f:
        rows = list(csv.DictReader(f))
    assert len(rows) == 5
    for length, row in zip(range(300, 341, 10), rows):
        aluminium = stands + fittings + (length+78)*10*120
        mass = Q(1240*length*34*20 + 2700*aluminium + 8500*brass, 10**6)
        displacement = 50*length**3 / (48*3000*inertia)
        stress = Q(50*length, 4)*10/inertia
        passing = displacement <= Q(521,1000) and stress <= Q(2001,1000) and length+78 <= Q(41001,100)
        for field, value in [("mass_g",mass),("actual_1",1.5),("actual_2",length+78),
                             ("actual_3",displacement),("actual_4",stress)]:
            assert isclose(float(row[field]), float(value), rel_tol=1e-12), (field, value, row[field])
        assert row["status"] == ("PASS" if passing else "FAIL")
        assert row["lightest_pass"] == ("true" if length == 300 else "false")
    assert isclose(float(rows[2]["mass_g"])-float(rows[0]["mass_g"]), 81.664)
    print("PASS · independent 21-piece mass, footprint, gap, peak travel, extreme-fiber stress and five design decisions")


with TemporaryDirectory() as folder:
    safety(Path(folder))
comparison()
independent()
