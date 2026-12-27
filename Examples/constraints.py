"""Programmable inspection examples. Run with PYTHONPATH=SDK python3 Examples/constraints.py [--kernel]."""
from pathlib import Path
import sys
from spanvyr import Dimensions, Project, Requirement

def blocks(gap_mm:float) -> Project:
    model = Project.new("Two pads","51e078be-8da1-4ba6-98e9-a98e307f61df")
    a = model.add("Left","block",Dimensions(40,20,8))
    b = model.add("Right","block",Dimensions(40,20,8),origin_mm=(40+gap_mm,0,0))
    model.require(Requirement("Tool gap",a.id,"clearance",3,0.001,other=b.id))
    model.require(Requirement("Overall length",model.data["id"],"assemblyX",85,0.001))
    return model

def bores() -> Project:
    model = Project.open(Path(__file__).with_name("Bearing plate - requires FreeCAD.spanvyr"))
    plate = model.part("Bearing plate")
    feature = plate.data["features"][2]
    for metric,value in (("holeDiameter",10),("holeU",-45),("holeV",-24)):
        model.require(Requirement(metric,plate.id,metric,value,0.001,feature=feature["id"],axis="Y"))
    return model

if __name__=="__main__":
    for gap,expected in [(2,"FAIL"),(4,"PASS"),(6,"FAIL")]:
        report = blocks(gap).verify()
        print(gap,"mm gap",[(r.requirement.id,r.status,r.actual) for r in report.results])
        if report.status != expected:
            raise SystemExit(1)
    if "--kernel" in sys.argv:
        model = bores()
        report = model.verify()
        print("Kernel",[(r.requirement.id,r.status,r.actual) for r in report.results])
        if report.status != "PASS":
            raise SystemExit(1)
        if "diameter 10 mm · local U, V (-45, -24) mm" not in model.run("test","--format","md").decode():
            raise SystemExit("Missing nominal hole inputs in Markdown")
        model.data["parts"][0]["features"][2]["offset"][0] += 0.001
        report = model.verify()
        if [r.status for r in report.results] != ["PASS","FAIL","PASS"]:
            raise SystemExit(1)
        print("PASS · moving only local X by 1 mm fails only the U location test")
