#!/usr/bin/env python3
"""Ask an independent CAD application to parse the actual Swift export fixtures."""
from pathlib import Path
import subprocess, sys, tempfile

root = Path(__file__).resolve().parents[1]
python = Path("/Applications/FreeCAD.app/Contents/Resources/bin/python")
if not python.is_file():
    if "--required" in sys.argv:
        raise SystemExit("FreeCAD unavailable")
    print("SKIP · no local FreeCAD installation")
    raise SystemExit()

check = r"""
import sys, math
from pathlib import Path
sys.path.insert(0,str(Path(sys.executable).parents[1]/"lib"))
import FreeCAD, Mesh, Part
folder = Path(sys.argv[1])
for ext in ("stl","obj","step"):
    path = str(folder / ("Blocks." + ext))
    if ext == "step":
        part = Part.read(path)
        assert part.isValid() and len(part.Solids) == 2
    else:
        part = Mesh.Mesh(path)
        assert part.CountFacets == 24 and part.isSolid(), ext
    box = part.BoundBox
    assert all(math.isclose(a,b,abs_tol=1e-5) for a,b in zip(
        (box.XMin,box.XMax,box.YMin,box.YMax,box.ZMin,box.ZMax),(-25,25,-5,5,-5,5))), (ext,box)
    assert math.isclose(part.Volume,2000,abs_tol=1e-3), (ext,part.Volume)
    print("PASS · mirrored cubes",ext,"volume mm³",round(part.Volume,6),"extents 50 × 10 × 10 mm")
"""
with tempfile.TemporaryDirectory(prefix="StudioInterop-") as tmp:
    env = dict(PATH="/usr/bin:/bin",HOME=tmp,TMPDIR=tmp,FREECAD_USER_HOME=tmp)
    subprocess.run([python,"-I","-B","-c",check,root/"Build"],cwd=tmp,env=env,timeout=30,check=True)
