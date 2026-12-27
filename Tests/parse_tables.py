#!/usr/bin/env python3
"""Independent CSV reader for fixtures written through the production exporters."""
from pathlib import Path
from io import StringIO
import csv, math

folder = Path(__file__).resolve().parents[1]/"Build"

def read(name):
    text = (folder/(name+".csv")).read_bytes().decode("utf-8")
    assert text.endswith("\r\n") and "\n" not in text.replace("\r\n","")
    reader = csv.DictReader(StringIO(text,newline=""), strict=True)
    records = list(reader)
    assert records and all(None not in r and None not in r.values() for r in records)
    assert len(set(reader.fieldnames))==len(reader.fieldnames)
    print("PASS ·",name,len(records),"records ×",len(reader.fieldnames),"columns")
    return records

def close(actual, expected):
    assert math.isclose(float(actual),expected,abs_tol=1e-12,rel_tol=1e-9),(actual,expected)

a,b = read("Bill")
assert a["component"] == 'A "B", C' and a["copies"] == "2"
assert b["component"] == "'  +2" and b["material"] == "' @Start" and b["group"] == "'=10"
close(a["total_mass_kg"],0.0054)
beam = read("Beam")
close(beam[-1]["deflection_down_m"],10*0.1**3/(3*2.5e9*.02*.011**3/12))
close(beam[0]["top_stress_Pa"],6*10*.1/(.02*.011**2))
close(beam[0]["left_up_N"],10)
mixed = read("Mixed")
left,right = [r for r in mixed if r["point_side"]]
close(left["x_m"],.0375)
close(right["moment_top_tension_Nm"],float(left["moment_top_tension_Nm"]))
close(float(left["shear_N"])-float(right["shear_N"]),17)
close(mixed[-1]["moment_top_tension_Nm"],-.2)
rows = read("Truss")
joints = [r for r in rows if r["kind"]=="node"]
members = [r for r in rows if r["kind"]=="member"]
assert len(joints)==len(members)==3
close(joints[0]["Ry_N"],50)
close(joints[1]["Ry_N"],50)
close(members[0]["tension_N"],50)
close(members[1]["tension_N"],-50*math.sqrt(2))
trials = read("Experiments")
assert len(trials)==5 and {r["source"] for r in trials} == {"simulated"}
assert trials[-1]["absolute_percent_of_prediction"] == ""
close(trials[-1]["residual_m"],-.001)
assert [r["within_bound"] for r in trials]==["false","true","true","false","false"]
variants = read("Variants")
assert variants[0]["name"] == "'=4" and variants[1]["strength_weight"] == ""
grid = read("Sweep")
assert len(grid)==2925 and sum(g["feasible"]=="true" for g in grid)==232
best, = [r for r in grid if r["lightest"]=="true"]
assert best["profile"]=="iBeam" and best["pareto"]=="true"
close(best["mass_kg"],.0433008)
print("PASS · CSV shapes, units, labels, loads, uncertainty, challenge and numerical checks")
