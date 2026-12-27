"""Private, one-shot FreeCAD/OCCT adapter. Only data, never expressions or filenames, comes from a project.

Caller supplies a new, bounded working directory. Distances in the message and response are SI.
Only the geometry inside this file uses millimetres. Angles in messages are radians.
"""
import json
import math
import os
import sys
import traceback

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(sys.executable)), "lib"))
import FreeCAD as App
import Part

V = App.Vector
EX, EY, EZ = V(1,0,0), V(0,1,0), V(0,0,1)
AXES = {"X":EX, "Y":EY, "Z":EZ}

def check(flag, message):
    if not flag:
        raise ValueError(message)

def point(xyz):
    return V(*(c * 1000 for c in xyz))

def wire(vertices):
    return Part.makePolygon(vertices + [vertices[0]])

def placed(shape, frame):
    # Represent an improper rotation as reflection in local X followed by a proper rotation.
    a,b,c = (V(*v) for v in frame["columns"])
    copy = shape.copy()
    if a.cross(b).dot(c) < 0:
        copy = copy.mirror(V(0,0,0),EX)
        a = -a
    m = App.Matrix()
    m.A11,m.A21,m.A31 = a.x,a.y,a.z
    m.A12,m.A22,m.A32 = b.x,b.y,b.z
    m.A13,m.A23,m.A33 = c.x,c.y,c.z
    m.A14,m.A24,m.A34 = [x*1000 for x in frame["origin"]]
    copy.transformShape(m, False, False)
    return copy

def valid(shape, label):
    check(not shape.isNull() and len(shape.Solids) == 1, label + " must produce exactly one connected solid.")
    solid = shape.Solids[0]
    check(solid.isValid() and solid.isClosed(), label + " produced an open or invalid solid. Reduce the feature size.")
    check(math.isfinite(solid.Volume) and solid.Volume > 1e-9, label + " has no positive volume.")
    check(math.isfinite(solid.Area) and solid.Area > 0 and solid.BoundBox.DiagonalLength < 100000.0, label + " is outside the geometry range.")
    return solid

def profile(spec):
    params = spec["form"]
    kind = params["kind"]
    length = spec["size"]["width"] * 1000
    xy = [(p[0]*1000,p[1]*1000) for p in spec["outline"]]
    cx,cy = [v*1000 for v in spec["profileCenter"]]
    def section(z=0,scale=1,offset=0):
        return wire([V(cx+(x-cx)*scale+offset,cy+(y-cy)*scale,z) for x,y in xy])
    radius = params["radius"] * 1000
    angle = params["angle"]
    if kind == "extrude":
        return Part.Face(section(-length/2)).extrude(EZ*length)
    if kind == "loft":
        return Part.makeLoft([section(-length/2),section(length/2,params["scale"])],True,True)
    if kind == "revolve":
        check(min(x+radius for x,y in xy) > 1.e-4, "Move the profile away from the Y axis by increasing the offset.")
        return Part.Face(section(offset=radius)).revolve(V(0,0,0),EY,math.degrees(angle))
    if kind == "sweep":
        check(max(y for x,y in xy) < radius-1.e-4, "The bend radius must exceed the highest profile Y.")
        def curve(t):
            return V(0, radius*(1-math.cos(t)), radius*math.sin(t))
        arc = Part.Arc(curve(0),curve(angle/2),curve(angle)).toShape()
        return Part.Wire([arc]).makePipeShell([section()],True,False)
    raise ValueError("Unsupported profile operation.")

def source(spec):
    kind = spec["kind"]
    d = spec["size"]
    length,width,height,radius,thickness = [d[k]*1000 for k in ("length","width","height","radius","wall")]
    base = V(-length/2,-height/2,-width/2)
    start = V(0,-height/2,0)
    if kind in ("block","plate","beam"):
        shape = Part.makeBox(length,height,width,base)
        if kind == "beam":
            def slot(z,span):
                extra = max(0.2,length*0.01)
                return Part.makeBox(length+2*extra,height-2*thickness,span,V(base.x-extra,base.y+thickness,z))
            if d["profile"] == "box":
                shape = shape.cut(slot(base.z+thickness,width-2*thickness))
            elif d["profile"] == "iBeam":
                shape = shape.cut(slot(-width,width-thickness/2)).cut(slot(thickness/2,width))
        return shape
    if kind == "cylinder":
        return Part.makeCylinder(radius,height,start,EY)
    if kind == "cone":
        return Part.makeCone(radius,0,height,start,EY)
    if kind == "sphere":
        return Part.makeSphere(radius)
    if kind == "tube":
        return Part.makeCylinder(radius,height,start,EY).cut(Part.makeCylinder(radius-thickness,height+2,start-EY,EY))
    if kind == "sketch":
        return profile(spec)
    raise ValueError("Unsupported source geometry.")

def operation(shape, op, resolved):
    kind = op["kind"]
    amount = op["amount"]*1000
    axis = AXES[op["axis"]]
    bounds = shape.BoundBox
    if kind in ("fillet","chamfer"):
        edges = shape.Edges
        if not op["allEdges"]:
            edges = [edge for edge in edges if isinstance(edge.Curve,Part.Line) and
                     abs(edge.tangentAt(edge.FirstParameter).dot(axis)) > 0.999999]
        check(len(edges) > 0, "No straight edges parallel to that axis.")
        check(len(edges) <= 256, "Select a smaller edge group. At most 256 edges may be modified together.")
        if kind == "fillet":
            return shape.makeFillet(amount,edges)
        return shape.makeChamfer(amount,edges)
    if kind == "hole":
        a,b = [x*1000 for x in op["offset"]]
        center = {"X":V(bounds.Center.x,a,b),"Y":V(a,bounds.Center.y,b),"Z":V(a,b,bounds.Center.z)}[op["axis"]]
        extent = bounds.DiagonalLength+1
        cutter = Part.makeCylinder(amount,2*extent,center-axis*extent,axis)
        result = shape.cut(cutter)
        check(result.Volume < shape.Volume * (1-1.e-11), "The hole misses the solid. Check its centre and radius.")
        return result
    if kind == "shell":
        candidates = [face for face in shape.Faces if isinstance(face.Surface,Part.Plane) and face.normalAt(0,0).dot(axis) > 0.999999]
        check(candidates, "Shell needs a planar face facing the positive removal axis.")
        outer = max(candidates,key=lambda f:f.CenterOfMass.dot(axis))
        return shape.makeThickness([outer],-amount,0.0001)
    if kind in ("union","subtract","intersect"):
        operand = placed(resolved[op["operand"]],op["relative"])
        if kind == "union":
            return shape.fuse(operand).removeSplitter()
        if kind == "intersect":
            return shape.common(operand).removeSplitter()
        result = shape.cut(operand)
        check(result.Volume < shape.Volume*(1-1.e-11), "Subtraction removed no material. Check relative placement.")
        return result.removeSplitter()
    raise ValueError("Unknown feature type.")

def describe(shape):
    def xyz(v):
        return [v.x/1000,v.y/1000,v.z/1000]
    # Linear deflection in mm, in addition to the kernel's angular tolerance.
    tol = min(0.1,max(0.0001,shape.BoundBox.DiagonalLength/2200))
    vertices,faces = shape.tessellate(tol)
    check(0 < len(faces) <= 90000 and 0 < len(vertices) <= 100000, "Kernel tessellation exceeds the per-part limit. Simplify this feature.")
    return dict(volume=shape.Volume*1.e-9, surface=shape.Area*1.e-6, centroid=xyz(shape.CenterOfMass),
                vertices=[xyz(v) for v in vertices], faces=faces)

def inspect_pair(a, b):
    # Distance between boundaries alone can miss one solid inside another.
    # Classify a volumetric intersection first, including complete containment.
    try:
        shared = 0.0
        if a.BoundBox.intersect(b.BoundBox):
            common = a.common(b)
            if not common.isNull():
                check(common.isValid(), "The common shape is invalid.")
                for solid in common.Solids:
                    check(solid.isClosed() and solid.Volume > 0, "Invalid common volume.")
                    shared += solid.Volume
        check(math.isfinite(shared) and shared <= min(a.Volume,b.Volume)*1.000001+1.e-8,
              "Intersection larger than one of its source solids.")
        distance = 0.0 if shared > 0 else a.distToShape(b)[0]
        check(math.isfinite(distance) and distance >= 0, "No finite minimum distance.")
        return {"distance_m":distance*1.e-3,"intersection_m3":shared*1.e-9}
    except Exception as err:
        return {"error":str(err)[:180] or "Solid pair operation failed."}

def run():
    with open("input.json",encoding="utf-8") as file:
        message = json.load(file)
    check(message.get("version")==1, "Unsupported kernel request.")
    check(len(message["sources"])<=200, "Too many sources.")
    resolved,results = {},{}
    total = 0
    for spec in message["sources"]:
        name = spec["kind"]
        shape = valid(source(spec),name)
        for index,op in enumerate(spec["ops"]):
            step = "%s #%d" % (op["kind"].title(),index+1)
            try:
                shape = valid(operation(shape,op,resolved),step)
            except ValueError:
                raise
            except Exception as err:
                raise ValueError(step + " failed. Reduce its size or change the selected edges. " + str(err)[:120]) from err
        resolved[spec["id"]] = shape
        if spec["output"]:
            result = describe(shape)
            total += len(result["faces"])
            check(total <= 150000, "Reduce the number of complex features.")
            results[spec["id"]] = result
    reply = {"results":results,"occt":Part.OCC_VERSION,"freecad":".".join(App.Version()[:3])}
    if message.get("instances"):
        shapes = [placed(resolved[s["id"]],s["frame"]) for s in message["instances"]]
        if "inspectionPairs" in message:
            pairs = message["inspectionPairs"]
            check(1 <= len(pairs) <= 512, "Invalid pair count.")
            check(all(len(pair) == 2 and 0 <= pair[0] < pair[1] < len(shapes) for pair in pairs), "Invalid shape pair.")
            reply["contacts"] = [inspect_pair(shapes[i], shapes[j]) for i,j in pairs]
            return reply
        compound = Part.makeCompound(shapes)
        compound.exportStep("geometry.step")
        restored = Part.read("geometry.step")
        check(restored.isValid() and len(restored.Solids)==len(shapes), "STEP verification failed to recover every solid.")
        check(math.isclose(restored.Volume,compound.Volume,rel_tol=1.e-6,abs_tol=1.e-8), "STEP verification changed the total volume.")
        reply["stepCount"] = len(restored.Solids)
        reply["stepVolume"] = restored.Volume*1.e-9
    return reply

try:
    answer = run()
except Exception as error:
    traceback.print_exc()
    answer = {"error":str(error)[:400] or "The solid kernel could not complete that operation."}
with open("output.json","w",encoding="utf-8") as file:
    json.dump(answer,file,allow_nan=False,separators=(",",":"))
