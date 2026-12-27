#!/usr/bin/env python3
"""Independently compute the synthetic review file in mm and N to its stored decimal precision."""
from pathlib import Path
from fractions import Fraction as Q
import json

if not __debug__:
    raise SystemExit("Run without -O for fixture validation")
root = Path(__file__).resolve().parents[1]/"Examples"
projects = [json.loads(f.read_text(),parse_float=Q) for f in sorted(root.glob("*.spanvyr"))]
assert len(projects)==8
assert all(p["version"]=={"Beam fixture":2,"Adjustable gantry":3}.get(p["title"],1) and len(p["parts"])>0 for p in projects)
assert sum(len(p.get("observations",[])) for p in projects)==4
review, = [p for p in projects if p["title"]=="Flexure design review"]
assert len(review["savedVariants"])==2 and len(review["observations"])==4
# Two flanges 38 by 4 at ±10 mm and one central 4 by 16 web.
I = 2*(38*Q(4**3,12) + 38*4*100) + 4*Q(16**3,12)
for i,offset_um in enumerate((-18,9,-5,25),start=1):
    raw = review["observations"][i-1]
    inp = raw["input"]
    assert raw["source"]=="simulated" and raw["station"]==1 and inp["size"]["profile"]=="iBeam"
    for key,expected in dict(length=240,width=38,height=24,wall=4).items():
        assert 1000*inp["size"][key]==expected
    load = Q(10*i,4)
    assert inp["load"]["force"]==load and inp["material"]["modulus"]==3_000_000_000
    assert raw["instrument"]==dict(gain=1,zero=0,bound=Q(1,100000))
    value = (load*240**3/(3*3000*I)+Q(offset_um,1000))/1000
    assert raw["raw"]==Q(round(value*10**12),10**12)
print("PASS · eight examples · no manual records · four simulated dial values confirmed by independent rational calculation")
