"""One documented code edit. Compare CLI, SDK and native exports without executing assignments."""
import argparse
from dataclasses import asdict
from hashlib import sha256
import json
from math import isclose
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

from spanvyr import Project

ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "Build" / "spanvyr"
EXAMPLE = ROOT / "Examples" / "Adjustable gantry.spanvyr"


def cli(*args, expected=0):
    run = subprocess.run([CLI, *args], capture_output=True, timeout=45)
    assert run.returncode == expected, (args, run.returncode, run.stderr.decode(errors="replace"))
    assert run.stdout, args
    return run.stdout


def materialize(stage, original, code):
    path = stage / "project.py"
    path.write_bytes(code.encode())
    data = cli("apply-code", EXAMPLE, "--scope", "project", "--source", path)
    model = stage / "project.spanvyr"
    model.write_bytes(data)
    assert cli("code", model, "--scope", "project") == path.read_bytes()
    sdk = original.with_parameter_source(code)
    assert sdk.parameter_source() == code and sdk.data == json.loads(data)
    assert Project.open(model).parameter_source() == code
    return model, sdk


def check_row(row, typed):
    expected = asdict(typed)
    expected["requirement"] = {k:v for k,v in expected["requirement"].items() if v is not None}
    assert row == expected, (row,expected)
    assert row["method"] and row["explanation"]
    if row["status"] == "UNSUPPORTED":
        assert row["actual"] is None
    else:
        assert row["actual"] is not None


def check(directory, native):
    original = Project.open(EXAMPLE)
    initial = original.parameter_source()
    assert initial.count("p_running_gap = -1") == 1 and initial.count("p_span = 320") == 1
    clear = initial.replace("p_running_gap = -1","p_running_gap = 1.5  # guide clearance in mm")
    short = clear.replace("p_span = 320","p_span = 190")
    cases = [("initial",initial,"FAIL",1),("clear",clear,"PASS",0),("short",short,"UNSUPPORTED",1)]
    revisions = set()
    if directory:
        directory.mkdir(parents=True,exist_ok=False)
    with TemporaryDirectory() as temp:
        for name, source, status, exit_code in cases:
            path, design = materialize(Path(temp), original, source)
            canonical = path.read_bytes()
            if name == "initial":
                assert canonical == EXAMPLE.read_bytes()
            uid = sha256(canonical).hexdigest()
            assert uid not in revisions
            revisions.add(uid)
            raw = cli("test",path,expected=exit_code)
            markdown = cli("test",path,"--format","md",expected=exit_code)
            assert raw == design.run("test") and markdown == design.run("test","--format","md")
            result = json.loads(raw)
            typed = design.verify()
            assert typed.status == status == result["status"]
            assert typed.revision == result["revision"] == uid and uid.encode() in markdown
            assert typed.inputs == result["inputs"] == design.data
            assert [s.unit for s in typed.results] == ["mm","mm","mm","MPa"]
            assert len(result["results"]) == 4
            for row, test in zip(result["results"],typed.results):
                check_row(row,test)
            first, footprint, motion, stress = typed.results
            assert isclose(first.actual,0 if name=="initial" else 1.5,abs_tol=1e-12)
            assert first.status == ("FAIL" if name=="initial" else "PASS")
            assert isclose(footprint.actual,268 if name=="short" else 398)
            if name == "short":
                assert motion.status == stress.status == "UNSUPPORTED"
                assert b"UNSUPPORTED" in markdown
            else:
                inertia = 34*20**3/12
                assert isclose(motion.actual,50*320**3/(48*3000*inertia),rel_tol=1e-12)
                assert isclose(stress.actual,50*320*10/(4*inertia),rel_tol=1e-12)
            if native:
                for suffix, data in [("model.json",canonical),("json",raw),("txt",markdown),("source.txt",source.encode())]:
                    recorded = native / ("Parity-"+name+"."+suffix)
                    assert recorded.read_bytes() == data, f"Mac and CLI bytes differ for {name}.{suffix}"
            if directory:
                for suffix, data in [("spanvyr",canonical),("json",raw),("md",markdown),("txt",source.encode())]:
                    (directory / (name+"."+suffix)).write_bytes(data)
                if name == "clear":
                    design.export("report",directory / "clear-review.pdf",design.part("Crossbeam"))
            print(f"PASS · shared edit {name} · {status} · exit {exit_code} · {uid}")
    assert original.parameter_source() == initial
    label = "app, CLI and SDK" if native else "CLI and SDK"
    print(f"PASS · {label} matched all three model revisions, assignments, units, checks, JSON and Markdown")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run with assertions enabled.")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output",type=Path)
    parser.add_argument("--native",type=Path)
    args = parser.parse_args()
    check(args.output,args.native)
