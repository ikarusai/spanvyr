"""End-to-end offline test independent of the IDE and its beam section implementation."""
import json
import math
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess
import sys
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"SDK"))
from spanvyr import Project, Requirement, ENGINE, ALUMINIUM
fixture = ROOT/"Examples/Beam fixture.spanvyr"

def run(rc,*args):
    result = subprocess.run([ENGINE,*args],capture_output=True,timeout=60)
    assert result.returncode == rc,(args,result.stderr)
    return result.stdout

def reference(t):
    clear_web = 24-2*t
    flange = 38*t**3/12 + 38*t*((24-t)/2)**2
    inertia = 2*flange + t*clear_web**3/12
    return 10*240**3/(3*3000*inertia), (2*38*t+t*clear_web)*240*0.00124

with TemporaryDirectory() as folder:
    dest = Path(folder)
    p = Project.open(fixture)
    beam = p.part("Test beam")
    for t in (1,1.5,2,4):
        beam.wall_mm = t
        result = p.simulate(beam)
        d,m = reference(t)
        assert math.isclose(d,result.peak_mm,rel_tol=1e-12)
        assert math.isclose(m,result.mass_g,rel_tol=1e-12)
        assert p.verify().status == ("PASS" if t==1.5 else "FAIL")
    source = dest/"parameters.py"
    edited = dest/"changed.spanvyr"
    source.write_bytes(run(0,"code",fixture).replace(b"wall_mm = 1",b"wall_mm = part.height_mm / 16"))
    edited.write_bytes(run(0,"apply-code",fixture,"--source",source))
    assert json.loads(run(1,"test",fixture))["status"] == "FAIL"
    report = json.loads(run(0,"test",edited))
    assert report["status"] == "PASS"
    assert report["revision"] == json.loads(run(0,"build",edited))["revision"]
    assert report["revision"].encode() in run(0,"test",edited,"--format","md")
    assert len(run(0,"export",edited,"--format","stl","--part",beam.id)) > 84
    assert b"\nv " in run(0,"export",edited,"--format","obj")
    run(2,"export",edited,"--format","obj","--output",edited)
    run(2,"test",edited,"--format","xml")
    run(2,"simulate",fixture,"--part","bad")
    run(1,"test",ROOT/"Examples/Warren bridge.spanvyr")
    assert "Planar" in json.loads(run(0,"simulate",ROOT/"Examples/Warren bridge.spanvyr"))["method"]
    source.write_text("import os\n")
    run(2,"apply-code",edited,"--source",source)
    run(2,"validate",source)
    malformed = json.loads(edited.read_bytes())
    malformed["requirements"][0]["silentlyIgnore"] = True
    source.write_text(json.dumps(malformed))
    run(2,"test",source)
    del malformed["requirements"][0]["silentlyIgnore"]
    malformed["parts"][0]["size"]["wall"] = 0.0018
    source.write_text(json.dumps(malformed))
    run(2,"validate",source)
    # A repeated requirement can be decoded differently in different languages.
    for spelling in ('"expected"',r'"\u0065xpected"'):
        altered = json.dumps(json.loads(edited.read_bytes())).replace('"expected":',spelling+' : 900, "expected":',1)
        source.write_text(altered)
        run(2,"test",source)
        try:
            Project.open(source)
            raise AssertionError("Ambiguous requirement accepted")
        except ValueError as exc:
            assert "Duplicate" in str(exc)
    beam.material = ALUMINIUM
    assert p.simulate(beam).peak_mm < 0.04
    p.require(Requirement("No solver",p.part("Anchor block").id,"deflection",100))
    assert p.verify().results[-1].status == "UNSUPPORTED"
    try:
        beam.wall_mm = -1
        raise AssertionError("Negative dimension accepted")
    except ValueError:
        pass
print("PASS · SDK, CLI, independent flange/web oracle, malformed input, reports, mesh exports and return codes")

from spanvyr import BeamLoad, Dimensions
def template():
    fresh = Project.new("Simple span","2d74ae1a-0eb2-40e5-a30a-28b23d550abc")
    sample = fresh.add("Span","beam",Dimensions(300,25,15),load=BeamLoad(20,"simple",0.5))
    left = fresh.add("A","block",Dimensions(),origin_mm=(0,-100,0))
    right = fresh.add("B","block",Dimensions(),origin_mm=(75,-100,0))
    fresh.require(Requirement("Envelope",fresh.data["id"],"assemblyX",300,0.001))
    fresh.require(Requirement("Clear",left.id,"clearance",35,0.0001,other=right.id))
    fresh.require(Requirement("Bend",sample.id,"deflection",1))
    return fresh

demo = template()
analysis = demo.simulate(demo.part("Span"))
assert math.isclose(analysis.peak_mm,20*300**3/(48*3000*(25*15**3/12)),rel_tol=1e-12)
assert demo.verify().status == "PASS"
assert demo.verify().revision == template().verify().revision
md = demo.run("test","--format","md").decode()
assert "Production assembly · world X" in md and "75, -100, 0 | 55 to 95" in md
assert "| Clear | PASS | 35 | ≥ 35 |" in md
demo.part("B").data["pose"]["origin"][0] = 0.074
changed = demo.run("test","--format","md").decode()
assert "74, -100, 0 | 54 to 94" in changed and "| Clear | FAIL | 34 | ≥ 35 |" in changed
assert demo.verify().results[1].status == "FAIL"
print("PASS · typed Python project from scratch, reproducible UUIDs, box gap and simple span oracle")
