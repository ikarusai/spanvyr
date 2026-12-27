from pathlib import Path
import json
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(root/"SDK"),str(root/"Plugins")]
from spanvyr import Project
from spanvyr.plugins import Registry
from compliance import TipCompliance

fixture = root/"Examples/Beam fixture.spanvyr"
original = fixture.read_bytes()
model = Project.open(fixture)
part = model.part("Test beam")
registry = Registry(TipCompliance())
out = registry.run("example.tip-compliance",model,part.id)
assert abs(out.values["mm_per_N"]-0.14034232807455664)<1e-12
try:
    registry.run("example.tip-compliance",model,model.part("Anchor block").id)
    raise AssertionError("Invalid plugin domain")
except ValueError:
    pass

def session(scopes=(),file=fixture,extra=()):
    options = [word for scope in scopes for word in ("--allow",scope)]
    commands = []
    def request(op,params=None):
        msg = dict(jsonrpc="2.0",method=op,params=params or {})
        if op != "notifications/initialized":
            msg["id"] = len(commands)
        commands.append(json.dumps(msg))
    request("tools/list")
    request("initialize",dict(protocolVersion="2025-06-18",capabilities={},clientInfo=dict(name="test",version="1")))
    request("notifications/initialized")
    request("tools/list")
    for name,args in [("inspect",{}),("simulate",dict(part=part.id)),("verify",{}),
                      ("propose",dict(part=part.id,field="wall_mm",value=1.5)),("apply",{}),
                      ("inspect",dict(path="other")),("propose",dict(part=part.id,field="wall_mm",value=-1))]:
        request("tools/call",dict(name=name,arguments=args))
    for name,args in extra:
        request("tools/call",dict(name=name,arguments=args))
    proc = subprocess.run([sys.executable,"-I","-B",root/"Integrations/server.py",file,*options],
                          capture_output=True,input="\n".join(commands)+"\n",text=True,timeout=45,check=True)
    return {m["id"]:m for m in map(json.loads,proc.stdout.splitlines())}

def payload(res,idx):
    return json.loads(res[idx]["result"]["content"][0]["text"])

default = session()
assert "error" in default[0]
assert [t["name"] for t in default[3]["result"]["tools"]] == ["inspect"]
assert len(payload(default,4)["parts"]) == 22
assert all("error" in default[n] for n in (5,6,7,8,10))
assert default[9]["result"]["isError"]
full = session(("inspect","simulate","verify","propose"))
assert full[1]["result"]["protocolVersion"] == "2025-06-18"
assert payload(full,5)["peak_mm"] == model.simulate(part).peak_mm
assert payload(full,6)["status"] == "FAIL"
proposal = payload(full,7)
assert proposal["proposal"]["revision"] == payload(full,6)["revision"]
assert not proposal["applied"] and "error" in full[8] and full[10]["result"]["isError"]
part.wall_mm = 1.5
assert proposal["candidate"] == model.verify().revision
assert original == fixture.read_bytes()
gantry = root/"Examples/Adjustable gantry.spanvyr"
before = gantry.read_bytes()
beam = Project.open(gantry).part("Crossbeam")
extra = [("parameters",{}), ("cases",dict(part=beam.id)), ("fit",dict(minimum_mm=0)),
         ("fit",dict(minimum_mm=True)), ("propose",dict(part=beam.id,field="length_mm",value=420))]
denied = session((),gantry,extra)
assert all("error" in denied[n] for n in range(11,16))
study = session(("parameters","cases","fit","propose"),gantry,extra)
assert "error" in study[4] and "error" in study[6]
assert payload(study,11)["values"]["running_gap"] == -1
assert payload(study,12)["travel"]["name"] == "Centre lift"
assert payload(study,13)["overlaps"] == 2
assert payload(study,11)["revision"] == payload(study,12)["revision"] == payload(study,13)["revision"]
assert study[14]["result"]["isError"] and study[15]["result"]["isError"]
assert gantry.read_bytes() == before
print("PASS · scoped MCP parameter, envelope and fit tools with linked-edit rejection")
print("PASS · MCP stdio, handshake, scope denial, native report and simulation, no writes, independently reproduced proposal, calculator plugin")
