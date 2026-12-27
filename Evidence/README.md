# Native sessions and reference outputs

[Walkthrough](Walkthrough.mp4) · [Captioned three-minute demo](Demo.mp4) · [Text walkthrough](../Docs/Tutorials.md) · [Selected test output](Checks.txt)

The images and silent movies show the running macOS application. The native harness drives the controls and records the contents of its own window. The three-minute edit slows two sessions for reading and adds captions below the window. These are calculations and simulated observations.

| Review | Views | Evidence |
|---|---|---|
| Adjustable gantry | [Design](Gantry.png) · [Links](Parameters.png) · [Section](GuideSection.png) · [Isolation](Isolated.png) | [Initial interference](Gantry/tight-fit/fit.pdf) · [Workshop model](Gantry/workshop/model.spanvyr) |
| Shared edit | [Diagnostic](SharedDiagnostic.png) · [Edited assignment](CodeGap.png) · [Checks](CodeClear.png) | [Source](CodeEdit/clear.txt) · [PDF](CodeEdit/clear-review.pdf) · [Unsupported result](CodeEdit/short.json) |
| Independent cases | [Light](Envelope.png) · [Dark](EnvelopeDark.png) · [Configuration ranking](Configurations.png) | [Reactions](Gantry/workshop/cases.csv) · [Model report](Gantry/workshop/review.pdf) · [Span study](Gantry/spans.pdf) |
| Beam fixture | [Starting failure](Fail.png) · [Code](Regenerated.png) · [Result](Pass.png) · [Variants](Variants.png) | [Before](Fixture/before.md) · [After](Fixture/after.md) · [Mesh](Fixture/beam.stl) |
| Engineering methods | [Planar truss](Bridge.png) · [Beam convergence](Convergence.png) · [Synthetic evidence](Experiment.png) | [Study report](Design-review.pdf) · [Drawing](Flexure-rig.pdf) |
| Layouts | [Compact](Compact-Simulation.png) · [Larger type](Large-Equations.png) · [Portrait](Portrait-Assembly.png) | [Test source](../Tools/EntryLayouts.swift) |

To reproduce the movies on a Mac with FFmpeg, run the following from a trusted checkout. These steps replace generated media. Native window timing can vary. Inspect the caption timing before accepting a new recording.

```sh
python3 -B Tools/build.py --check demo fixture-demo
python3 -B Tools/demo.py
STUDIO_SNAPSHOTS=Build/Snapshots/FixtureMovie STUDIO_MOVIE=Build/Fixture.mp4 python3 -B Tools/demo.py
python3 -B Tools/film.py
```
