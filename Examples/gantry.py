"""Run with PYTHONPATH=SDK python3 Examples/gantry.py NEW_DIRECTORY."""
from pathlib import Path
import sys

from spanvyr import Project


def main(out: Path) -> None:
    out.mkdir(parents=True, exist_ok=False)
    design = Project.open(Path(__file__).with_name("Adjustable gantry.spanvyr"))
    saved = design.compare()
    if not saved.best or saved.best.input["label"] != "Workshop":
        raise SystemExit("The saved configurations have no expected passing design")
    passing = saved.design(saved.best.id)
    for ext in ("json", "csv", "pdf"):
        (out / ("configurations." + ext)).write_bytes(design.run("compare", "--format", ext))
        (out / ("spans." + ext)).write_bytes(passing.run(
            "compare", "--vary", "span", "--from", "300", "--to", "340", "--count", "5", "--format", ext))
    for preset, expected, clashes in (("Tight fit", "FAIL", 2), ("Workshop", "PASS", 0), ("Long span", "FAIL", 0)):
        project = design.configured(preset=preset)
        beam = project.part("Crossbeam")
        fit, envelope, checks = project.inspect_fit(), project.envelope(beam), project.verify()
        print(f"{preset} · {fit.overlaps} overlaps · {envelope.travel.name} "
              f"{envelope.travel.value:.5f} mm · checks {checks.status}")
        if (checks.status, fit.overlaps, fit.unsupported, envelope.status) != (expected, clashes, 0, "CALCULATED"):
            raise SystemExit("Unexpected checks, geometry or study warnings")
        folder = out / preset.lower().replace(" ", "-")
        folder.mkdir()
        project.save(folder / "model.spanvyr")
        for action in ("parameters", "fit", "cases", "test"):
            options = ["--part", beam.id] if action == "cases" else []
            (folder / (action + ".json")).write_bytes(project.run(action, *options))
            if action in ("fit", "cases"):
                (folder / (action + ".csv")).write_bytes(project.run(action, *options, "--format", "csv"))
                (folder / (action + ".pdf")).write_bytes(project.run(action, *options, "--format", "pdf"))
        if fit.status == checks.status == "PASS":
            project.export("obj", folder / "assembly.obj")
            project.export("report", folder / "review.pdf", beam)


if __name__ == "__main__":
    main(Path(sys.argv[1]))
