"""Reference measurements in millimetres for the included digital example only."""
import csv
from fractions import Fraction as Q
import json
import math
from pathlib import Path
import struct
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
folder = root / "Evidence" / "Fixture"
before,after = (json.loads((folder/(name+".json")).read_bytes()) for name in ("before","after"))
assert before["status"]=="FAIL" and after["status"]=="PASS" and before["revision"]!=after["revision"]
for report,t in [(before,Q(1)),(after,Q(3,2))]:
    assert report["inputs"]["parts"][0]["size"]["wall"] == float(t/1000)
    assert len(report["results"])==5
    assert all(row["status"]=="PASS" for row in report["results"][1:])
    web = 24-2*t
    area = 2*38*t+web*t
    inertia = 2*(38*t**3/12+38*t*((24-t)/2)**2)+t*web**3/12
    delta = 10*240**3/(3*3000*inertia)
    assert abs(report["results"][0]["actual"]-float(delta))<1e-12
    assert abs(report["results"][1]["actual"]-float(area*240*Q(124,100000)))<1e-12

with (folder/"candidates.csv").open() as f:
    rows = list(csv.DictReader(f))
    winners = [r for r in rows if r["lightest"]=="true"]
    assert len(rows)==2925 and len(winners)==1
    assert winners[0]["feasible"]=="true" and winners[0]["pareto"]=="true"
    print("PASS · candidate table",len(rows),"rows,",sum(r["feasible"]=="true" for r in rows),"feasible,",sum(r["pareto"]=="true" for r in rows),"Pareto")

mesh = (folder/"beam.stl").read_bytes()
n, = struct.unpack_from("<I",mesh,80)
assert len(mesh)==84+n*50
points = []
volume = 0
for i in range(n):
    vector = struct.unpack_from("<9f",mesh,96+i*50)
    a,b,c = (vector[j:j+3] for j in (0,3,6))
    points.extend((a,b,c))
    volume += sum(a[j]*(b[(j+1)%3]*c[(j+2)%3]-b[(j+2)%3]*c[(j+1)%3]) for j in range(3))/6
assert [max(axis)-min(axis) for axis in zip(*points)]==[240,24,38]
assert math.isclose(volume,float(area*240),rel_tol=1e-7)
print(f"PASS · component STL {n} triangles, 240 × 24 × 38 mm, {volume:g} mm³")
if "--kernel" in sys.argv:
    program = """
import os,sys,math
sys.path.insert(0,os.path.join(os.path.dirname(os.path.dirname(sys.executable)),"lib"))
import FreeCAD,Part
shape=Part.read(sys.argv[1])
assert len(shape.Solids)==1 and shape.isValid() and shape.Solids[0].isClosed()
assert abs(shape.Volume-34920)<1.e-5
b=shape.BoundBox
assert all(abs(x-y)<1.e-5 for x,y in zip((b.XLength,b.YLength,b.ZLength),(240,24,38)))
print("PASS · component STEP readback, one closed solid, volume",shape.Volume,"mm³")
"""
    subprocess.run(["/Applications/FreeCAD.app/Contents/Resources/bin/python","-I","-B","-c",program,folder/"beam.step"],check=True)
print("PASS · both reports match independently derived displacement and mass")
