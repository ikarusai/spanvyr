"""Independent project/CLI acceptance tests for the gantry exercise."""
import csv
import ast
import json
from math import isclose
from pathlib import Path
import sys

from spanvyr import BeamLoad, DimensionLink, Dimensions, LoadCase, Project, Requirement


def rejected(fn):
    try:
        fn()
    except ValueError:
        return
    raise AssertionError("Unexpected acceptance")


def check(out):
    base = Project.open(Path(__file__).parents[1] / "Examples" / "Adjustable gantry.spanvyr")
    source = base.parameter_source()
    assert len(ast.parse(source).body) == 6
    assert "p_guide = p_rail_width / 2 + 3 + p_running_gap" in source
    changed = "# running gap in mm\n"+source.replace("p_running_gap = -1", "p_running_gap = 1.5")
    from_code = base.with_parameter_source(changed)
    assert from_code.verify().status == "PASS" and base.verify().status == "FAIL"
    assert from_code.parameter_source() == changed
    assert from_code.configured(span=350).parameter_source() == changed.replace("320","350")
    assert from_code.with_parameter_source(source).verify().revision == base.verify().revision
    assert from_code.compare().design(1).parameter_source().startswith("# running gap in mm")
    rejected(lambda: base.with_parameter_source(source+"import sys"))
    rejected(lambda: base.with_parameter_source(source.replace("p_span = 320","p_span = p_half * 2")))
    rejected(lambda: base.run("code","--scope","project","--part",base.part("Crossbeam").id))
    rejected(lambda: base.run("code","--scope","all"))
    print("PASS · Python syntax, shared assignments, comment preservation and code scope boundaries")
    for folder, span, expected in (("tight-fit", 320, "FAIL"), ("workshop", 320, "PASS"), ("long-span", 440, "FAIL")):
        path = out / folder
        p = Project.open(path / "model.spanvyr")
        beam = p.part("Crossbeam")
        assert beam.length_mm == span and p.parameters()["half"] == span/2
        assert isclose(p.part("Left foot").data["pose"]["origin"][0], -span/2000)
        assert isclose(p.part("Base plate").length_mm, span + 78)
        e, report, fit = p.envelope(beam), p.verify(), p.inspect_fit(kernel=False)
        assert report.status == expected and e.revision == report.revision == fit.revision
        # Symmetric, simply supported point load in N and mm. The independent
        # section calculation also catches a swapped width and depth.
        force, inertia, E = 40 * 1.25, 34 * 20**3 / 12, 3000
        assert e.travel.name == e.stress.name == "Centre lift"
        assert isclose(e.travel.value, force * span**3 / (48 * E * inertia), rel_tol=1e-11)
        assert isclose(e.stress.value, (force * span/4)*10/inertia, rel_tol=1e-11)
        assert isclose(e.travel.x_mm, span/2)
        assert isclose(e.cases[2]["peak_mm"], 5 * .120 * span**4 / (384 * E * inertia), rel_tol=1e-11)
        assert e.cases[1]["left_N"] == e.cases[1]["right_N"] == 25
        assert len(e.stations) >= 121 and e.stations[-1]["x_mm"] == span
        assert len(fit.pairs) == 21 * 20 // 2 and not fit.unsupported
        assert len(list(csv.DictReader((path / "fit.csv").read_text().splitlines()))) == len(fit.pairs)
        assert len(list(csv.DictReader((path / "cases.csv").read_text().splitlines()))) == 3
        for file in path.glob("*.json"):
            assert json.loads(file.read_bytes())["revision"] == report.revision
        for name in ("cases.pdf","fit.pdf"):
            assert (path / name).read_bytes().startswith(b"%PDF-")
        if folder == "tight-fit":
            assert fit.overlaps == 2 and fit.status == "FAIL"
            assert all(isclose(q["common_mm3"], 36 * 20 * 1) for q in fit.pairs[:2])
        else:
            guide = p.part("Front guide")
            measured = p.inspect_fit(1.5, beam, guide)
            assert measured.status == "PASS" and len(measured.pairs) == 1
            assert isclose(measured.pairs[0]["gap_mm"], 1.5)
            assert p.inspect_fit(1.51, guide, beam).insufficient == 1
            assert fit.status == "PASS" and not fit.overlaps
    assert (out / "workshop" / "assembly.obj").stat().st_size > 1000
    assert (out / "workshop" / "review.pdf").read_bytes().startswith(b"%PDF-")
    assert not (out / "long-span" / "assembly.obj").exists()
    configurations = base.compare()
    assert configurations.passing == 1 and configurations.bestIndex == 1
    assert configurations.best.input["label"] == "Workshop"
    corrected = configurations.design(1)
    rejected(lambda: configurations.design(0))
    assert corrected.verify().status == "PASS" and base.verify().status == "FAIL"
    span_study = corrected.compare(vary="span", start=300, stop=340, count=5)
    assert span_study.passing == 3 and span_study.bestIndex == 0
    assert [p.status for p in span_study.points] == ["PASS"]*3 + ["FAIL"]*2
    assert span_study.design(0).part("Crossbeam").length_mm == 300
    assert span_study.points[0].mass_g < span_study.points[1].mass_g
    assert all(p.revision == span_study.design(p.id).verify().revision for p in span_study.points[:3])
    no_pass = corrected.compare(minimum_mm=1)
    assert no_pass.best is None and no_pass.passing == 0
    assert corrected.compare(fit=False).best.inspection is None
    rejected(lambda: corrected.compare(fit=False,minimum_mm=1))
    rejected(lambda: corrected.compare(vary="guide",start=1,stop=2,count=3))
    rejected(lambda: corrected.compare(vary="span",start=2))
    rejected(lambda: corrected.compare(vary="span",start=1,stop=2,count=42))
    rejected(lambda: base.run("compare","--from","300"))
    for name, model in (("configurations", configurations), ("spans", span_study)):
        assert (out / (name+".pdf")).read_bytes().startswith(b"%PDF-")
        data = json.loads((out / (name+".json")).read_bytes())
        assert data["revision"] == model.revision
        with (out / (name+".csv")).open() as f:
            rows = list(csv.DictReader(f))
        assert len(rows) == len(model.points)
        for row, point in zip(rows, model.points):
            assert row["revision"] == point.revision
            assert row["status"] == point.status and int(row["pairs"]) == 210
            assert row["lightest_pass"] == str(point.id == model.bestIndex).lower()
            assert isclose(float(row["actual_3"]), 50 * float(row["param_span"])**3 / (48 * E * inertia))
    print("PASS · configuration ranking, span sweep and individual revision recovery")
    revised = base.configured(preset="Workshop", span=400, rail_width=38)
    assert revised.parameters()["half"] == 200 and revised.parameters()["guide"] == 23.5
    assert base.parameters()["running_gap"] == -1 and base.part("Crossbeam").length_mm == 320
    assert json.loads(base.run("configure","--set","running_gap=1/2"))["version"] == 3
    rejected(lambda: base.configured(span="half"))
    rejected(lambda: base.configured(unknown=0))
    rejected(lambda: base.inspect_fit(-.01))
    rejected(lambda: base.inspect_fit(second=base.part("Crossbeam")))
    rejected(lambda: base.inspect_fit(1, base.part("Crossbeam"), base.part("Crossbeam")))
    rejected(lambda: base.run("cases", "--part", base.part("Sled").id))
    rejected(lambda: base.run("configure","--set","span=300","--set","span=350"))
    rejected(lambda: base.run("configure","--preset","Workshop","--set","span=0"))
    p = Project.new("SDK study", "9df82763-c8df-45f1-b3cf-6db66e3c60b0")
    b = p.add("Beam","beam",Dimensions(length_mm=300, width_mm=30, height_mm=12))
    p.add_case(b,LoadCase("Lift",BeamLoad(force=-20),1.5))
    rejected(lambda: p.add_case(b,LoadCase("Lift",BeamLoad())))
    assert p.envelope(b).travel.name == "Lift"
    link = DimensionLink(b.id, "length_mm", "pitch * 3")
    q = p.with_parameters({"pitch":120},[link],{"Short":{"pitch":80}})
    assert b.length_mm == 300 and q.part(b.id).length_mm == 360
    assert q.configured(preset="Short").part(b.id).length_mm == 240
    q.require(Requirement("Stress", b.id, "caseStress", 1))
    assert q.verify().status == "UNSUPPORTED"  # Large deflection cannot certify a limit.
    q.part(b.id).height_mm = 24
    assert q.verify().status == "FAIL" and q.data["version"] == 3
    q.part(b.id).length_mm = 220
    rejected(lambda: q.run("validate"))
    print("PASS · linked designs, contact boundaries, independent envelope checks and SDK/CLI errors")


if __name__ == "__main__":
    check(Path(sys.argv[1]))
