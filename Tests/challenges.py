#!/usr/bin/env python3
"""Re-enumerate the two challenge grids entirely in mm and N. No app import."""
import math

def grid(span,modulus,force,highest,bend_cap,stress_cap,mass_cap):
    acceptable = []
    for width in range(12,41,2):
        for height in range(10,highest+1):
            for section in ("I","box","solid"):
                for wall in ([2.0] if section=="solid" else [1.5,2,2.5,3,3.5,4]):
                    if section=="solid":
                        pieces=[(width,height,0)]
                    else:
                        pieces=[(width,wall,(height-wall)/2)]*2
                        pieces += [(wall,height-2*wall,0)]*(1 if section=="I" else 2)
                    inertia=sum(b*h**3/12 + b*h*y*y for b,h,y in pieces)
                    mass=sum(b*h for b,h,y in pieces)*span*1.24e-3
                    bend=force*span**3/(3*modulus*inertia)
                    stress=force*span*height/(2*inertia)
                    if (mass<=mass_cap and bend<=bend_cap and stress<=stress_cap and stress<=0.002*modulus and
                            span>=10*height and bend<=.05*span):
                        acceptable.append((mass,bend,section,width,height,wall))
    return len(acceptable),min(acceptable)

for args,n,winner,geom in [
    ((240,3000,10,24,1,12,90),232,43.3008,("I",38,24,1.5)),
    ((180,2500,32,18,2.5,5,70),79,41.9616,("I",40,18,2))
]:
    count,best=grid(*args)
    assert count==n and math.isclose(best[0],winner,rel_tol=1.e-12) and best[2:]==geom,(count,best)
    print("PASS ·",args[0],"mm ·",count,"feasible ·",round(best[0],6),"g ·",best[2:])
