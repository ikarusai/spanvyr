#!/usr/bin/env python3
"""Independent exact-rational beam oracle. Integrates virtual work, never calls the Swift shape routines."""
from fractions import Fraction as Q
from pathlib import Path
import csv, math, os, subprocess

ROOT = Path(__file__).resolve().parents[1]
os.chdir(ROOT)

def cubic_integral(fn,a,b):
    # Simpson's 3/8 rule integrates a polynomial of degree at most three exactly.
    h = (b-a)/3
    return (b-a)*(fn(a)+3*fn(a+h)+3*fn(a+2*h)+fn(b))/8 if a!=b else Q(0)

def rectangles(shape,b,h,t):
    # (breadth,depth,vertical distance of centroid from neutral axis), disjoint positive pieces.
    if shape == "solid": return [(b,h,0)]
    if shape not in ("box","iBeam"): raise ValueError(shape)
    flanges = [(b,t,(h-t)/2),(b,t,(t-h)/2)]
    webs = [(t,h-2*t,0)] * (2 if shape=="box" else 1)
    return flanges+webs

def expected(row):
    L,b,h,t,E,rho,P,a,q,C,x = [Q(row[k]) for k in "Lmm Bmm Hmm Tmm E_GPa density P a_pct q C x_pct".split()]
    E *= 1000  # N/mm²
    a,x,q,C = a*L/100,x*L/100,q/1000,C*1000
    rect = rectangles(row["profile"],b,h,t)
    A = sum(w*d for w,d,y in rect)
    I = sum(w*d**3/12+w*d*y*y for w,d,y in rect)
    reaction_moment = P*a+q*L*L/2+C
    simple = row["support"] == "simple"
    RR = reaction_moment/L if simple else Q(0)
    RL = P+q*L-RR
    fixed = 0 if simple else reaction_moment
    def m(s):
        return fixed-RL*s+q*s*s/2+P*max(Q(0),s-a)
    def virtual(s):
        # A downward unit force at the requested observation point.
        if simple: return -min(x,s)*(L-max(x,s))/L
        return max(Q(0),x-s)
    splits = sorted({Q(0),L,a,x})
    work = sum(cubic_integral(lambda v:m(v)*virtual(v),start,end) for start,end in zip(splits,splits[1:]))
    # Apply a unit moment, using each open interval's one-sided limit at the split.
    rotation = Q(0)
    for start,end in zip(splits,splits[1:]):
        before = end <= x
        def virtual_couple(s):
            if simple: return s/L if before else s/L-1
            return Q(1) if before else Q(0)
        rotation += cubic_integral(lambda v:m(v)*virtual_couple(v),start,end)
    # Sum vertical forces on the left of the section. Include an interior point load
    # at the probe, but at the far end use the section just inside the beam.
    passed = x > a or (x==a and x<L)
    shear = RL-q*x-(P if passed else 0)
    stress = m(x)*h/(2*I)
    return dict(A=A/10**6,I=I/10**12,mass=A*L*rho/10**9,RL=RL,RR=RR,M0=fixed/1000,
                w=work/(E*I*1000),M=m(x)/1000,sigma=stress*10**6,epsilon=stress/E,
                theta=rotation/(E*I),V=shear)

def main():
    assert cubic_integral(lambda z:z**3,Q(0),Q(2))==4
    subprocess.run([ROOT/"Build/StudioTests","--oracle"],check=True)
    comparisons=0
    with (ROOT/"Build/AnalyticalCases.csv").open() as f:
        rows=list(csv.DictReader(f))
    assert len(rows)==2592
    tolerance = dict(A=1.e-16,I=1.e-20,mass=1.e-12,RL=1.e-11,RR=1.e-11,M0=1.e-11,
                     w=1.e-13,M=1.e-11,sigma=1.e-6,epsilon=1.e-14,theta=1.e-12,V=1.e-10)
    for i,row in enumerate(rows):
        for key,target in expected(row).items():
            actual=float(row[key])
            # Do not let an absolute tolerance hide tiny nonzero deformations.
            bound = 0.0 if target and key in ("w","theta") else tolerance[key]
            if not math.isclose(actual,float(target),rel_tol=2.e-10,abs_tol=bound):
                raise AssertionError((i,key,actual,float(target),row))
            comparisons+=1
    print("PASS · exact virtual work ·",len(rows),"stations,",comparisons,"independent comparisons")
if __name__=="__main__": main()
