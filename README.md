# IKARUS SPANVYR

[![Native build and source checks](https://github.com/ikarusai/spanvyr/actions/workflows/requirements.yml/badge.svg?branch=main)](https://github.com/ikarusai/spanvyr/actions/workflows/requirements.yml) · [Download 0.5.0](https://github.com/ikarusai/spanvyr/releases/tag/v0.5.0) · [Apache 2.0](LICENSE)

**Engineering Studio for macOS**

IKARUS Engineering & Research

Define physical requirements as tests, edit a design in code or in 3D, and see which requirements each revision passes in a native macOS workspace.

[Quickstart](#run-locally) · [43-second walkthrough](Evidence/Walkthrough.mp4) · [Three-minute demo](Evidence/Demo.mp4) · [Tutorials](Docs/Tutorials.md) · [Developer guide](Docs/Developer.md) · [Verification](Docs/Verification.md)

![A 320 mm crossbeam selected in a 21-component gantry, with linked dimensions in the inspector](Evidence/Gantry.png)

The first project opens with two guide collisions. Change one shared value, rerun the four checks, then compare mass and predicted travel across five spans. The Swift app, CLI and typed Python SDK use one model and calculation engine. Every verification report identifies the exact project revision.

> For education and research. Results describe nominal geometry and analytical simulations. They provide no certified load rating or physical validation.

## Run locally

Use an Apple silicon Mac with Metal, Swift 6, Command Line Tools, a macOS SDK and Python 3.9 or later. Clone the release and build the app locally.

```sh
git clone --branch v0.5.0 https://github.com/ikarusai/spanvyr.git
cd spanvyr
python3 -B Tools/build.py
open "./IKARUS SPANVYR.app"
```

If you downloaded the source ZIP, verify it with `shasum -a 256 -c SHA256SUMS` in the same folder as the ZIP and `SourceFiles.txt`. Extract it and run the last two commands inside the extracted directory.

The deployment target is macOS 14. Local verification covered macOS 26.7.3 on Apple silicon. Source builds use an ad hoc signature. No notarized binary is included. The native path works offline without package downloads. An installed FreeCAD enables additional solid features and STEP. See [dependencies](Docs/Dependencies.md).

**Earlier projects** open through File → Open. Saving a legacy `.structura` project prompts for a new `.spanvyr` copy. Both use UTF-8 JSON. [Format and migration](Docs/Format.md) covers versions 1–3 and script imports.

## Make a design requirement executable

Run `Tools/cli.sh`, then try this example in the same checkout.

```sh
PYTHONPATH=SDK python3 -B - <<'PYTHON'
from spanvyr import Project
initial = Project.open("Examples/Adjustable gantry.spanvyr")
source = initial.parameter_source()
revised = initial.with_parameter_source(
    source.replace("p_running_gap = -1", "p_running_gap = 1.5  # guide clearance in mm")
)
for design in (initial, revised):
    report = design.verify()
    count = sum(row.status == "PASS" for row in report.results)
    print(report.status, count, "of", len(report.results), report.revision[:12])
PYTHON
```

Expect `FAIL 3 of 4 53d360b6e96e` and `PASS 4 of 4 15c5a5ac433a`. The original remains unchanged. Run full Python only after reviewing it. The built-in Code editor interprets a limited assignment grammar. See the [security policy](SECURITY.md).

![The guide assignment in Code alongside the regenerated gantry](Evidence/CodeGap.png)

## Inspect and improve the adjustable gantry

Choose **File → Example Projects → Adjustable gantry**. A fresh installation opens it automatically. Select **Crossbeam** and use Save As to keep your own copy.

1. **Parameters** (⌘9) shows six variables driving 26 fields across 21 components. Follow the uses of `span` to the stands, base and beam. Edit a formula and use ⌘Z to reverse the entire regeneration.
2. **Interference** (⌥⌘R) inspects all 210 instance pairs. Choose **Isolate pair** or **Section detail**. Each guide intrudes 1 mm into the beam. A 36 × 20 × 1 mm overlap accounts for 720 mm³ of shared volume on each side.
3. **Compare configurations** in Parameters opens **Design study** (⌥⌘Y). Inspect each candidate without editing the current document. Select **Workshop** and choose **Apply sample**. The guides move apart, leaving 1.5 mm of nominal clearance on each side. Press ⌘R to check the result.
4. **Load cases** (⌥⌘L) compares three independent loads on the simply supported crossbeam. Inspect peak travel. A 40 N centre load with a 1.25 factor governs at 160 mm. The mathematical model excludes hardware weight.
5. In **Design study**, vary `span` from 300 through 340 with five samples. The first three pass. At 300 mm the modeled assembly weighs 81.664 g less than Workshop. The result ranks these five samples only. Export CSV, JSON or a PDF before applying a new design.

| Configuration | Guide fit | Peak travel | Worst stress | Checks passed |
|---|---|---:|---:|---:|
| Tight fit | 2 overlaps | 0.501961 mm | 1.764706 MPa | 3 of 4 |
| Workshop | 1.5 mm clear | 0.501961 mm | 1.764706 MPa | 4 of 4 |
| Long span | 1.5 mm clear | 1.304902 mm | 2.426471 MPa | 1 of 4 |

To fix the same gap in [Code → Project](Evidence/CodeGap.png), change `p_running_gap = -1` to `p_running_gap = 1.5  # guide clearance in mm` on the initial model. The preview and both linked guides update together. See the [matching PDF](Evidence/CodeEdit/clear-review.pdf), [exact source](Evidence/CodeEdit/clear.txt) and [developer commands](Docs/Developer.md). The primary load and the worst case have different results. Check the load envelope for the governing value.

[Section and fit PDF](Evidence/Gantry/tight-fit/fit.pdf) · [Configuration comparison](Evidence/Gantry/configurations.pdf) · [Workshop model](Evidence/Gantry/workshop/model.spanvyr) · [Workshop report](Evidence/Gantry/workshop/review.pdf) · [Five samples](Evidence/Gantry/spans.csv)

![Independent crossbeam load cases and signed envelope in dark mode](Evidence/EnvelopeDark.png)

The [gantry revision diff](Evidence/gantry-diff.json) identifies both moving guides. The [fixture revision diff](Evidence/Fixture/fixture-diff.json) records the change in travel and mass.

## Make the beam fixture pass

![Beam fixture with the Python parameter editor, Metal preview and visual inspector](Evidence/Regenerated.png)

1. Open **File → Example Projects → Beam fixture**. The blue test beam is selected. The 22 components share one document. Its 10 N tip force is specified separately from the hanger.
2. Press **⌘R**. Peak travel exceeds the 1 mm limit. Expand the row to see the method, expectation and tolerance.
3. Under **Verify → Optimize**, save the starting variant. In **Code**, replace `part.wall_mm = 1` with `part.wall_mm = part.height_mm / 16`. Or enter **1.5** in Design → Geometry → Wall and press Return.
4. Check the model and mass. In **Simulation**, inspect the force and support, probe the diagram and toggle true scale. Press **⌘R** again. All five checks should pass.
5. Save the new variant, then use **Optimize → Compare**. Use **Apply design** to revisit the other one. **⇧⌘G** compares the current model with a file, the previous edit, or a saved Git revision.
6. **Verify → Report** writes JSON or Markdown for the live revision. **Export** also offers both check reports, meshes, drawings, analytical tables and optional STEP. Choose Component to export the beam alone. Save As to keep a new working file.

| Nominal beam calculation | Starting design | Revised design |
|---|---:|---:|
| Wall thickness | 1.0 mm | 1.5 mm |
| Predicted peak displacement | 1.403423 mm | 0.984166 mm |
| Beam mass | 29.1648 g | 43.3008 g |
| Requirements met | 4 of 5 | 5 of 5 |

See the [starting report](Evidence/Fixture/before.md), [corrected project](Evidence/Fixture/corrected.spanvyr), [passing report](Evidence/Fixture/after.md) and [candidate table](Evidence/Fixture/candidates.csv).

The revised beam adds 14.136 g and reduces predicted travel by about 30%. The remaining nominal displacement margin is only 0.0158 mm before the test tolerance. There are no physical measurements for this example.

![Failing displacement check with calculated quantity, bound and tolerance](Evidence/Fail.png)

## Reproduce the result

```sh
Tools/ci.sh
Build/spanvyr compare "Examples/Adjustable gantry.spanvyr" --format csv
Build/spanvyr cases Build/CI/Gantry/workshop/model.spanvyr --format csv
Build/spanvyr simulate Build/CI/corrected.spanvyr
Build/spanvyr test Build/CI/corrected.spanvyr --format md
```

The first command builds the Swift CLI, checks the intentional failures and runs both [Python examples](Examples/fixture.py) and [gantry comparisons](Examples/gantry.py). Build/CI contains the projects, reports, a beam STL, OBJ assemblies and comparison tables. The script moves existing CI output aside. For envelope, clearance and bore cases see [constraints.py](Examples/constraints.py). The [pull-request workflow](.github/workflows/requirements.yml) uses the same command.

Run `Tools/verify.sh --kernel --optimized` in an interactive Mac session for the complete release checks. Remove `--kernel` to allow a Mac without FreeCAD to skip kernel-specific checks. [Verification](Docs/Verification.md) describes the test boundaries.

## Scope

- **Design** includes primitives, constrained profiles, DXF profile import, placement, assembly, measurement, sectioning and history. [Geometry capabilities](Docs/FeatureMatrix.md)
- **Code** is a live subset of Python numeric assignments. The typed [SDK](SDK/spanvyr/__init__.py) also supports explicitly run Python scripts. Project files never launch user scripts.
- **Simulation** covers analytical beams, a 1D convergence study and planar trusses. [Theory and limitations](Docs/Mechanics.md)
- **Verify** includes test results, design search, saved variants, manual and simulated experiments. [Project format](Docs/Format.md)
- **Export** covers documentation and shape exchange. [Git, plugins, local MCP and CI](Docs/Developer.md)

## Documentation and licensing

[Feature matrix](Docs/FeatureMatrix.md) · [Architecture](Docs/Architecture.md) · [Screenshots and reports](Evidence/README.md) · [Release notes](CHANGELOG.md) · [Roadmap](Docs/Roadmap.md) · [Contributing](CONTRIBUTING.md)

Original code, examples, documentation and project media are available under the [Apache License 2.0](LICENSE). Third-party components and platform assets retain their own terms. See [NOTICE](NOTICE), [dependencies](SBOM.cdx.json), [asset provenance](Docs/Assets.md) and [AI assistance](Docs/Contributions.md).

IKARUS SPANVYR continues the STRUCTURA project. It is independent of the [Ikarus finite element framework](https://github.com/ikarus-project/ikarus) and GTSoft SPAN.
