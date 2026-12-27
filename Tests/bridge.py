#!/usr/bin/env python3
"""Independent Warren-bridge check. Exact joint equilibrium, then unit loads.

The production solver assembles displacement stiffness. This script uses no
stiffness matrix and reads only the finished SI results CSV for comparison.
"""
import csv
import math
from fractions import Fraction as Q
from pathlib import Path

if not __debug__:
    raise SystemExit("Do not disable the reference assertions.")

# As drawn, in integer mm. Bottom chord from left to right, then upper chord.
xy = [(60*i-180, -29) for i in range(7)] + [(60*i-150, 29) for i in range(6)]
members = [(i, i+1) for i in range(6)] + [(i, i+1) for i in range(7,12)]
members += [(i, j) for i in range(7) for j in range(7,13) if abs(xy[i][0]-xy[j][0]) == 30]
restraints = (0,1,13)  # horizontal and vertical at first node, vertical at last bottom node
n = 2*len(xy)
assert n == len(members)+len(restraints) == 26
E = 69e9
area = math.pi * 0.0025**2

# A column represents N/mm times the member vector. This keeps every entry rational.
system = [[Q(0) for _ in range(2*n)] for _ in range(n)]
lengths = []
for k,(i,j) in enumerate(members):
    lengths.append(math.dist(xy[i],xy[j]))
    for axis in range(2):
        delta = Q(xy[j][axis]-xy[i][axis])
        system[2*i+axis][k] = delta
        system[2*j+axis][k] = -delta
for k,axis in enumerate(restraints):
    system[axis][len(members)+k] = Q(1)
for k in range(n):
    system[k][n+k] = Q(-1)  # applied unit load to right or upwards, moved to RHS

# Solve for all unit-load cases by elimination on [A | -I], with no floating pivots.
for k in range(n):
    pivot = next(i for i in range(k,n) if system[i][k])
    system[k], system[pivot] = system[pivot], system[k]
    p = system[k][k]
    system[k] = [x/p for x in system[k]]
    for i in range(n):
        if i != k and system[i][k]:
            multiple = system[i][k]
            system[i] = [y-multiple*x for x,y in zip(system[k],system[i])]
solution = [row[n:] for row in system]
actual = [-120*row[7] for row in solution]  # 4th bottom joint, downward
assert actual[-3:] == [0,60,60]
# B0 forces +60*30/58 N along the 60 mm chord. T0 carries two horizontal
# components of the same size into the top chord, in compression.
assert actual[members.index((0,1))] == Q(30,58)
assert actual[members.index((0,7))] == -Q(60,58)
assert actual[members.index((7,8))] == -Q(60,58)
force = [x*l for x,l in zip(actual,lengths)]
extension = [f*l/(1000*E*area) for f,l in zip(force,lengths)]
# Virtual work u = sum(n_unit * extension). Member lengths are in mm.
motion = [math.fsum(solution[k][dof]*l*extension[k] for k,l in enumerate(lengths)) for dof in range(n)]

file = Path(__file__).resolve().parents[1]/"Build"/"Warren.csv"
with file.open(newline="",encoding="utf8") as f:
    rows = list(csv.DictReader(f))
nodes = [r for r in rows if r["kind"]=="node"]
bars = [r for r in rows if r["kind"]=="member"]
assert len(nodes)==13 and len(bars)==23 and len(rows)==36
assert sorted(int(x["id"]) for x in nodes) == list(range(1,14))
assert sorted(int(x["id"]) for x in bars) == list(range(1,24))
comparisons = 0
def check(row,field,expected,atol=1e-14):
    global comparisons
    if not math.isclose(float(row[field]),expected,rel_tol=2e-10,abs_tol=atol):
        raise AssertionError((row["kind"],row["id"],field,row[field],expected))
    comparisons += 1

for row in rows:
    check(row,"area_m2",area,1e-18)
    check(row,"E_Pa",E)
    check(row,"density_kg_m3",2700)
for row in nodes:
    i = int(row["id"])-1
    assert row["support"] == {0:"Pin",6:"Roller · Y fixed"}.get(i,"Free")
    for d,axis in enumerate("xy"):
        dof = 2*i+d
        check(row,axis+"_m",xy[i][d]/1000)
        check(row,"F"+axis+"_N",-120 if dof==7 else 0)
        check(row,"u"+axis+"_m",motion[dof],1e-16)
        check(row,"R"+axis+"_N",60 if dof in (1,13) else 0,1e-10)
seen = set()
for row in bars:
    pair = tuple(sorted((int(row["from_node"])-1,int(row["to_node"])-1)))
    assert pair not in seen
    seen.add(pair)
    k = members.index(pair)
    check(row,"length_m",lengths[k]/1000)
    check(row,"tension_N",force[k],1e-10)
    check(row,"extension_m",extension[k],1e-16)
    check(row,"stress_Pa",force[k]/area,1e-6)
    check(row,"strain",force[k]/(area*E),1e-14)
assert seen==set(members)
print(f"PASS · Warren · exact joint equilibrium / unit-load work · 13 nodes, 23 members, {comparisons} numeric comparisons")
print(f"Centre uy {1000*motion[7]:.10f} mm · axial range {min(force):.7f} to {max(force):.7f} N · vertical reactions 60 N each")
