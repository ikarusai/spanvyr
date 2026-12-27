#!/usr/bin/env python3
"""Exercise the installed kernel directly, with analytic fixtures independent of Swift."""
from pathlib import Path
import json, math, subprocess, tempfile, sys

ROOT = Path(__file__).resolve().parents[1]
PYTHON = Path("/Applications/FreeCAD.app/Contents/Resources/bin/python")
if not PYTHON.is_file():
    if "--required" in sys.argv: raise SystemExit("FreeCAD unavailable")
    print("SKIP · no installed FreeCAD")
    raise SystemExit()

def execute(sources, instances=()):
    with tempfile.TemporaryDirectory(prefix="SolidTests-") as tmp:
        root = Path(tmp)
        env = dict(PATH="/usr/bin:/bin", HOME=tmp,TMPDIR=tmp,FREECAD_USER_HOME=tmp)
        (root/"input.json").write_text(json.dumps(dict(version=1,sources=sources,instances=instances)))
        p = subprocess.run([PYTHON,"-I","-B",ROOT/"Bridge/Kernel.py"],cwd=root,env=env,
                           capture_output=True,text=True,timeout=30)
        if p.returncode or not (root/"output.json").exists():
            raise SystemExit("Kernel process failure "+str(p.returncode)+" "+p.stderr[-400:])
        answer = json.loads((root/"output.json").read_text())
        if "error" in answer and "misses" not in answer["error"]: print(p.stderr[-400:])
        if instances:
            step = root/"geometry.step"
            assert step.is_file() and step.read_text(errors="replace").startswith("ISO-10303-21;"), answer
        return answer

def test():
    box = dict(length=.02,width=.012,height=.01,radius=.005,wall=.001,profile="solid")
    frame = dict(origin=[0,0,0],columns=[[1,0,0],[0,1,0],[0,0,1]])
    def feat(kind,axis="Y",allEdges=True):
        return dict(kind=kind,axis=axis,amount=.001,offset=[0,0],allEdges=allEdges)
    def sample(name,kind="block",ops=(),form="extrude",profile="solid"):
        return dict(id=name,kind=kind,size={**box,"profile":profile},ops=ops,output=True,
                    outline=[[-.01,-.005],[.01,-.005],[.01,.005],[-.01,.005]],profileCenter=[0,0],
                    form=dict(kind=form,scale=.5,radius=.06,angle=math.pi/2))
    items = []
    expected = {}
    def add(volume,*args,**kwargs):
        data = sample(*args,**kwargs)
        items.append(data)
        expected[data["id"]] = volume
    pi = math.pi
    add(2400,"box")
    add(2400-18*9*10,"shell",ops=[feat("shell")])
    add(2400-4*(1-pi/4)*10,"fillet",ops=[feat("fillet",allEdges=False)])
    add(2400-20,"chamfer",ops=[feat("chamfer",allEdges=False)])
    add(2400-10*pi,"hole",ops=[feat("hole")])
    add(2400-20*8*10,"section","beam",profile="box")
    add(20*(24+8),"ibeam","beam",profile="iBeam")
    add(5**2*10*pi,"cyl","cylinder")
    add(9*10*pi,"tube","tube")
    add(pi*250/3,"cone","cone")
    add(pi*500/3,"sphere","sphere")
    add(2400,"extrude","sketch")
    add(2400*(1+.5+.25)/3,"loft","sketch",form="loft")
    add(20*10*pi*.5*60,"revolve","sketch",form="revolve")
    add(20*10*pi*.5*60,"sweep","sketch",form="sweep")
    for kind,volume in [("union",3600),("subtract",1200),("intersect",1200)]:
        add(volume,kind,ops=[{**feat(kind),"operand":"box","relative":{**frame,"origin":[.01,0,0]}}])
    instances = [dict(id=s["id"],frame={**frame,"origin":[i*.2,0,0]}) for i,s in enumerate(items)]
    reply = execute(items,instances)
    assert "error" not in reply,reply.get("error")
    for label,value in expected.items():
        found = reply["results"][label]
        assert math.isclose(found["volume"]*1e9,value,rel_tol=1.e-8), (label,found["volume"]*1e9,value)
        assert found["surface"] > 0 and len(found["vertices"])>3
        faces = found["faces"]
        assert all(len(t)==3 for t in faces)
        print("PASS", label,round(value,6),"mm³",len(faces),"triangles")
    assert reply["stepCount"]==len(expected)
    assert math.isclose(reply["stepVolume"]*1e9,sum(expected.values()),rel_tol=1.e-6)
    miss = sample("miss",ops=[{**feat("hole"),"offset":[1,1]}])
    failure = execute([miss])
    assert "misses" in failure.get("error","")
    print("PASS · STEP re-import of",len(items),"solids and invalid-hole rejection · FreeCAD",reply["freecad"],"OCCT",reply["occt"])

if __name__ == "__main__": test()
