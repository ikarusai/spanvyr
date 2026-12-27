# Two reproducible design reviews

[Watch both reviews in three minutes](../Evidence/Demo.mp4) or follow the steps below. The first 108 seconds cover the gantry. The remaining 72 seconds cover the cantilever fixture. Both projects are nominal analytical simulations. The examples contain no measured results.

From the source root, build the CLI and regenerate all reports in a fresh output tree.

```sh
Tools/ci.sh
```

The script moves an existing Build/CI directory aside. The first failing report in each example is intentional. A command-line `test` returns 1 for a failed or unsupported suite and 2 for an input or execution error. The script checks those distinctions.

## 1 · Move two guides with one assignment

Open **File → Example Projects → Adjustable gantry**. Choose **Save As**. Select the crossbeam. In **Parameters** inspect the six variables and 26 links. The parameter `guide = rail_width / 2 + 3 + running_gap` drives two positions with opposite signs. The guide is 6 mm thick. It starts 1 mm inside the beam.

1. Press ⌘R. The clearance check fails. Inspect Interference with ⌥⌘R. There are 21 × 20 / 2 = 210 pairs. Isolate a highlighted pair, then open the section. Each overlap is 36 × 20 × 1 = 720 mm³. The test concerns the front guide. Interference checks both guides.
2. In Code → Project, change `p_running_gap = -1` to `p_running_gap = 1.5  # guide clearance in mm`. Both guides move out by 2.5 mm. Press ⌘R. Four checks now pass. Undo and redo to compare. The [saved source](../Evidence/CodeEdit/clear.txt) preserves the comment.
3. Open Load cases with ⌥⌘L. The primary force is 30 N at 60% of span. The centre lift applies 40 N × 1.25 at midspan. The third case applies 120 N/m over the span. They are independent. They exclude self-weight and the hardware load. The factored 50 N case governs travel and stress.
4. In Parameters choose Compare configurations. Inspect each row before applying a design. The [configuration report](../Evidence/Gantry/configurations.pdf) records the same comparisons. To repeat a study from the SDK, use the script below.

```sh
PYTHONPATH=SDK python3 -B - <<'PYTHON'
from spanvyr import Project
base = Project.open("Examples/Adjustable gantry.spanvyr")
source = base.parameter_source().replace(
    "p_running_gap = -1", "p_running_gap = 1.5  # guide clearance in mm"
)
clear = base.with_parameter_source(source)
assert [p.verify().status for p in (base, clear)] == ["FAIL", "PASS"]
assert [p.inspect_fit().overlaps for p in (base, clear)] == [2, 0]
assert len(clear.diff(base)["components"]) == 2
beam = clear.part("Crossbeam")
envelope = clear.envelope(beam)
assert len(envelope.cases) == 3 and envelope.travel.name == "Centre lift"
study = clear.compare(vary="span", start=300, stop=340, count=5)
assert study.passing == 3 and study.bestIndex == 0
for row in study.points:
    print(row.input["value"], row.status, round(row.mass_g, 4))
PYTHON
```

| Configuration | Span | Guide condition | Peak travel | Peak stress | Passing |
|---|---:|---|---:|---:|---:|
| Tight fit | 320 mm | Two overlaps | 0.501961 mm | 1.764706 MPa | 3/4 |
| Workshop | 320 mm | 1.5 mm clear | 0.501961 mm | 1.764706 MPa | 4/4 |
| Long span | 440 mm | 1.5 mm clear | 1.304902 mm | 2.426471 MPa | 1/4 |

The simply supported beam uses E = 3,000 N/mm² and I = 34 × 20³ / 12 mm⁴. For the centre case, peak travel is PL³/(48EI), extreme-fiber stress is (PL/4) × 10/I and each support carries 25 N. At L = 320 mm the peak is at 160 mm. The uniform load is 0.120 N/mm. Its peak is 5qL⁴/(384EI) = 0.240941 mm. The envelope takes the worst absolute peak. It never adds independent cases.

The guide minimum is 1 mm with 0.001 mm tolerance. Positive common volume fails regardless of tolerance. The maximum footprint is 410 ± 0.01 mm as an upper bound. Travel and stress limits are 0.52 mm and 2 MPa, each with 0.001 in the corresponding unit. The first three spans from 300 to 340 mm at 10 mm increments pass. The 300 mm design weighs 3,828.6672 g. Removing 20 mm from the rail and base saves 81.664 g relative to Workshop. This conclusion is limited to five samples. [Study table](../Evidence/Gantry/spans.csv)

```sh
current="Build/CI/Gantry/workshop/model.spanvyr"
Build/spanvyr cases "$current" --format csv
Build/spanvyr diff "$current" --against "Examples/Adjustable gantry.spanvyr"
Build/spanvyr test "$current" --format md
```

Workshop and the commented edit agree geometrically. The preset revision begins `4a22cedd76c7` and the commented edit begins `15c5a5ac433a`. Source annotations and literal spellings are part of the revision. Compare like revisions for parity. [Code and UI checks](../Tests/code_edit.py) also exercise an unsupported short span without fabricating a result.

## 2 · Reduce tip travel without crossing 50 g

Open **Beam fixture** and select **Test beam**. Press ⌘R. In Verify → Optimize, save the initial variant. Under Code → Component change the wall assignment to `part.wall_mm = part.height_mm / 16`. For an identical stored revision to the reference SDK run, edit the numeric field in Design to 1.5 mm instead. Inspect the diagrams in Simulation and run the same tests. Save and compare the revised variant.

```sh
original="Examples/Beam fixture.spanvyr"
revised="Build/CI/corrected.spanvyr"
Build/spanvyr simulate "$original"
Build/spanvyr simulate "$revised"
Build/spanvyr diff "$revised" --against "$original"
Build/spanvyr test "$revised" --format md
out=$(mktemp -d)
beam=45712110-C197-4AC0-8041-000000000001
Build/spanvyr export "$revised" --format stl --part "$beam" --output "$out/beam.stl"
Build/spanvyr export "$revised" --format report --part "$beam" --output "$out/beam.pdf"
```

With the optional kernel, use `Build/spanvyr export "$revised" --format step --part "$beam" --output "$out/beam.step"`. The [STEP](../Evidence/Fixture/beam.step) round trip produces one closed solid with 34,920 mm³ volume. The [STL](../Evidence/Fixture/beam.stl) has 44 triangles. Coordinates are millimetres. The [assembly OBJ](../Evidence/Fixture/fixture.obj) uses separate undeformed shells.

| Wall | Tip motion | Beam mass | Passing |
|---|---:|---:|---:|
| 1 mm | 1.403423 mm | 29.1648 g | 4/5 |
| 1.5 mm | 0.984166 mm | 43.3008 g | 5/5 |

For wall t, the clear web height is h = 24 − 2t. Area is 76t + ht. The second moment is 2 × (38t³/12 + 38t × ((24−t)/2)²) + th³/12. Apply the 10 N virtual tip force to a 240 mm cantilever with E = 3,000 N/mm². Tip motion is PL³/(3EI). Multiply area by 240 mm and 0.00124 g/mm³ for mass. The increased wall costs 14.136 g. Nominal margin is 0.015834 mm before the 0.001 mm allowance. The analytical model assumes a perfectly rigid clamp and does not infer a force from the visible hanger.

Compare the [before](../Evidence/Fixture/before.md) and [after](../Evidence/Fixture/after.md) reports. The separate bounded section search exports [2,925 candidates](../Evidence/Fixture/candidates.csv) with four feasible rows and three Pareto rows under its own search constraints. A passing nominal design is not proof of real-world performance.
