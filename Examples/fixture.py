"""Run explicitly with PYTHONPATH=SDK python3 Examples/fixture.py NEW_DIRECTORY."""
from pathlib import Path
import sys
from spanvyr import Project

def configure(part, wall_mm: float = 1.5) -> None:
    part.wall_mm = wall_mm

def main(out: Path) -> None:
    out.mkdir(parents=True,exist_ok=False)
    project = Project.open(Path(__file__).with_name("Beam fixture.spanvyr"))
    part = project.part("Test beam")
    for name in ("before","after"):
        if name == "after":
            configure(part)
        study = project.simulate(part)
        report = project.verify()
        print(name,report.status,study.peak_mm,"mm",study.mass_g,"g")
        (out / (name+".json")).write_bytes(project.run("test"))
        (out / (name+".md")).write_bytes(project.run("test","--format","md"))
        if report.status != ("FAIL" if name == "before" else "PASS"):
            raise SystemExit(1)
    project.save(out / "corrected.spanvyr")
    project.export("stl",out / "beam.stl",part)
    project.export("obj",out / "fixture.obj")

if __name__ == "__main__":
    main(Path(sys.argv[1]))
