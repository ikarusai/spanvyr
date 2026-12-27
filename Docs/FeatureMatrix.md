# Feature status · SPANVYR 0.5.0

This table covers the macOS source release. **Native** runs inside IKARUS SPANVYR. **Scoped** is a working native tool with the indicated model or workflow boundary. **Kernel** uses the optional local FreeCAD and Open CASCADE adapter. **Mixed** has separate native and kernel paths. Tests cited are examples of exercised paths, with commands and results in [Verification](Verification.md).

The five modes and their secondary workspaces share one document, hierarchy and inspector. The 3D workspaces add a Metal viewport, results, mesh diagnostics, history or diagrams. The other workspaces give the central area to the plotted data or document. Drag to orbit, Shift-drag to pan, scroll to zoom, or use the view menu and keyboard. Panels can be resized and hidden. Command search, text scaling, Reduce Motion, dark and light appearances and label-based controls are in the running app. [EntryAccess](../Tools/EntryAccess.swift) and [EntryLayouts](../Tools/EntryLayouts.swift) exercise these paths. A window minimum and Mac-specific adapters remain. Physical iPad use and a human VoiceOver session are unverified.

## New in 0.5

| Feature | Status | What works | Verification |
|---|---|---|---|
| Project parameters | Native | Project and component code editing, comments, named numbers, forward references, expressions, renaming, tracing uses, dimension and placement links, configurations and JSON exchange. Expressions evaluate scalar numbers. Linked targets use mm. | [Dependency tests](../Tests/StudyToolsTests.swift) |
| Load cases | Scoped | Primary plus 16 factored cases per uniform beam. Compare signed ranges and critical peaks in travel, stress and moment. Promote a case, check worst travel and stress and export reactions or stations. | [Independent formula checks](../Tests/workbench.py) |
| Interference | Mixed | Inspect production pairs, including hidden copies. Exact native box and sphere pairs, section diagrams for aligned boxes, conservative bounds for separation and optional OCCT common volume and gap. No deformation, tolerance stack or motion simulation. | [Geometric cases](../Tests/FitTests.swift) |
| Design study | Scoped | Regenerate and rank saved configurations or up to 41 samples of one independent input. Retain failures, check all requirements, optionally check fit and apply a passing sample in one undo step. | [Sample tests](../Tests/DesignStudyTests.swift) |
| Workspace tools | Native | Named cameras, selection isolation, unit-aware length entry, filtered hierarchy, log search, PNG rendering, named checks with tolerances and issue filtering. | [App tests](../Tools/EntryWorkbench.swift) |

## IDE capabilities

| Workflow | Status | Scope | Tests |
|---|---|---|---|
| Code | Scoped | Import and save assignment files. Live arithmetic assignments on component dimensions, density, modulus and beam force. Native diagnostics, syntax colours, Tab completion and a log. Trusted scripts run separately. | [IDE tests](../Tests/IDETests.swift), [native flow](../Tools/EntryIDE.swift) |
| Requirements | Scoped | World bounds for primitive assemblies, component envelope, nominal mass, box clearance, guarded through-holes and analytical beam travel. JSON and Markdown carry the model revision. | [Checks](../Sources/Analysis/Verification.swift), [independent calculations](../Tests/ide.py) |
| Construction and import | Scoped | Selected or world XY, YZ and ZX frames with offset, coordinate reference point, editable profile on a copied plane and one closed straight DXF LWPOLYLINE. | [Interoperation](../Tests/Interoperation.swift) |
| Revisions | Scoped | Per-file Git history and status, two scene renders, changes by UUID and matching beam comparisons. | [Review tests](../Tests/ReviewTests.swift) |
| Measurements | Scoped | Numeric CSV, original rows, uncertainty bars, predicted versus calibrated values. Data provenance is selected by the operator. | [Parser](../Sources/Analysis/MeasurementCSV.swift), [review tests](../Tests/ReviewTests.swift) |
| Automation | Scoped | Offline Swift CLI, Python bindings, local MCP stdio, explicit calculator plugin and CI script. No action can publish from the app. | [Integration tests](../Tests/integrations.py) |

## Design and CAD

| # | Tool | Status | Working scope and boundary | Evidence |
|---|---|---|---|---|
| 1 | Parametric bodies | Native | Block or cube, plate, beam, cylinder, sphere, cone, hollow tube and extruded custom section. The sketch is one closed loop. | [Geometry tests](../Tests/CoreTests.swift) |
| 2 | Dimensions | Native | Length, width, height, radius, thickness, cone half-angle and placement angles. Field edits convert to SI. Invalid values leave the previous model intact. | [Field interactions](../Tools/EntryAccess.swift) |
| 3 | Sketch | Scoped | Place construction points as snap targets. Draw or numerically insert lines, signed circular arcs, rectangles, circles and regular polygons in XY. Curves become chords for geometry and measurement. | [Sketch tests](../Tests/SketchTests.swift), [edit through UI](../Tools/EntryModeling.swift) |
| 4 | Constraints | Scoped | Earlier entities drive parallel, perpendicular and equal-length relations. Endpoint joins, loop closure, horizontal, vertical and fixed dimensions are editable. No general simultaneous constraint solver. | [Sketch tests](../Tests/SketchTests.swift) |
| 5 | Solid construction | Mixed | Native straight extrusion. Kernel supports revolution around Y, a circular YZ sweep and a two-section loft to a scaled copy. No arbitrary trajectory or independent loft sections. | [Profile cases](../Tests/SketchTests.swift), [volume cases](../Tests/kernel_test.py) |
| 6 | Booleans | Kernel | Union, subtract or intersect using another component in its relative frame. A valid single connected output solid is required. | [Kernel and rebuild tests](../Tests/KernelTests.swift) |
| 7 | Detail features | Kernel | Through holes on an axis, edge-group fillets and chamfers, inward shell through an outer positive-facing planar face. Edge selection is by axis or all edges. | [Independent volumes](../Tests/kernel_test.py), [hole sheet](../Tools/EntryModeling.swift) |
| 8 | Repetition | Native | Duplicate a source, repeat along an axis, rotate around a pivot, mirror across an axis-normal plane. Up to 32 instances per pattern. Children do not replicate with the parent. | [Instances](../Tests/AssemblyTests.swift), [mirrored exports](../Tests/interchange.py) |
| 9 | History and dependencies | Mixed | Editable ordered feature stack, suppression, tool and joint references, cycle checks, session history and undo/redo. The file retains operations. Undo history stays in memory. | [Kernel edits](../Tests/KernelTests.swift), [store](../Tests/StoreTests.swift) |
| 10 | Precision tools | Scoped | Local and world poses, grid snap, five bounding alignments per world axis, surface picking or typed datum, vertex and centroid measurement. Alignment verifies the regenerated primary mesh bounds. | [Placement](../Tests/AssemblyTests.swift), [landmarks](../Tests/StoreTests.swift) |
| 11 | Assemblies | Scoped | Named and grouped components, placement trees and one rigid, hinge or slider link per child. Kinematic positioning only. No mate loops, collisions, contact or joint reaction analysis. | [Joint cases](../Tests/AssemblyTests.swift) |
| 12 | Sections and explosion | Scoped | Axis-aligned clipping, intersection contours and mesh cut area, or visual separation. Area sums individual visible parts and can count overlaps. Original mass and exports are unchanged. | [Sections](../Tests/AssemblyTests.swift), [export invariance](../Tests/OutputTests.swift) |

## Engineering and simulation

| # | Tool | Status | Working scope and boundary | Evidence |
|---|---|---|---|---|
| 13 | Materials | Native | Six editable nominal presets including PLA and a 2.50 GPa reference. Density, Young’s modulus, Poisson ratio and a stress screen are stored. Poisson ratio is recorded but unused in these 1D models. | [Inputs](../Sources/Core/Material.swift), [all presets](../Tests/BeamTests.swift) |
| 14 | Physical properties | Mixed | Analytic or kernel mass, volume, surface and centroid. Beam area and second moment, sketch area, centroid and in-plane moments. Assembly and truss totals sum components or centreline bars. | [Core](../Tests/CoreTests.swift), [profiles](../Tests/SketchTests.swift), [OCCT](../Tests/KernelTests.swift) |
| 15 | Loading | Scoped | One signed beam point force at any station, full-span uniform line load and right-end couple together. Trusses accept nodal X and Y forces. Gravity is never inferred from hardware. | [Virtual work](../Tests/independent.py), [Warren](../Tests/bridge.py) |
| 16 | Supports | Scoped | Beam fixed left or pin left and roller right. Truss joint free, pinned or restrained in X or Y. Negative beam reactions require hold-down. Singular systems fail explicitly. | [Beam](../Tests/BeamTests.swift), [truss](../Tests/TrussTests.swift) |
| 17 | Static analysis | Scoped | Linear Euler–Bernoulli bending of an unmodified uniform beam and direct stiffness of pin-jointed planar rods. One eligible component at a time. | [Legacy comparison](../Tests/BeamTests.swift), [bridge equilibrium](../Tests/bridge.py) |
| 18 | Diagrams | Scoped | Applied loads, beam deflection, moment and shear, axial member force and joint movement. Point-force shear includes both limits. Diagram and viewport probes refer to the undeformed station. | [Picking and fields](../Tests/StudyTests.swift), [camera checks](../Tests/RenderingTests.swift) |
| 19 | Stress and strain | Scoped | Signed bending through beam depth or member axial results. MPa and microstrain legends with numerical readings. Display values interpolate. No 3D tensor stress recovery. | [Beam fields](../Tests/StudyTests.swift), [truss values](../Tests/bridge.py) |
| 20 | Deformation | Scoped | Labelled displayed motion multiplier, true scale where supported, manual motion slider, animation and Reduce Motion. Static fields remain at the analysed load. No time integration. | [Native flow](../Tools/EntryCheck.swift), [accessibility](../Tools/EntryAccess.swift) |
| 21 | Mesh inspection | Native | Surface wireframe and triangle modes. Closed topology, edge consistency, degeneracy, minimum normalised triangle shape and volume discrepancy. These diagnostics describe the displayed surface mesh. | [Mesh checks](../Tests/CoreTests.swift), [rendering](../Tests/RenderingTests.swift) |
| 22 | Finite elements | Scoped | Independent linear 1D Hermite beam formulation. Reactions, curvature stress, strain and convergence checked. The sheet compares 2–32 elements, and tests reach 64. No solid, shell or arbitrary CAD FEA. | [Element tests](../Tests/ElementTests.swift), [visible convergence](../Evidence/Convergence.png), [derivation](Mechanics.md) |
| 23 | Variant comparison | Scoped | Active beam and up to 24 frozen designs with dimensions, materials and load cases. Apply a saved input or compare it with other sections. Full CAD assemblies are outside this comparison. | [Search and snapshots](../Tests/SearchTests.swift), [native interaction](../Tools/EntryModeling.swift) |

## Optimization and experiments

| # | Tool | Status | Working scope and boundary | Evidence |
|---|---|---|---|---|
| 24 | Weight efficiency | Scoped | Point stiffness divided by weight and the single-force bending stress threshold divided by weight. Unsupported metrics show as unavailable. No buckling or joint capacity. | [Ratios](../Tests/SearchTests.swift), [definitions](Mechanics.md) |
| 25 | Sweeps and Pareto | Scoped | Up to 15,000 discrete cross sections, filter by feasibility, inspect each candidate, compare least mass and peak displacement. Fixed span and loading, one or multiple materials. | [Pairwise dominance](../Tests/SearchTests.swift) |
| 26 | Constrained design | Scoped | User limits on mass, stress, displacement and point stiffness plus material and model checks. Apply the least-mass feasible candidate or inspect why no designs passed. | [Independent grids](../Tests/challenges.py), [no-feasible UI case](../Tools/EntryModeling.swift) |
| 27 | Sensitivity | Scoped | Central log ratios from ±1% perturbations of section dimensions, span, density and modulus. Infeasible numerical perturbations and undefined log ratios are omitted. | [Power-law checks](../Tests/SearchTests.swift) |
| 28 | Experiment log | Scoped | Labelled manual beam dial measurements, position, zero, gain and calibrated absolute bound. Saved inputs are frozen. Simulated trials have a separate source and list. | [Notebook](../Tests/NotebookTests.swift), [synthetic fixtures](../Tests/review_example.py) |
| 29 | Compare evidence | Scoped | Signed residual, absolute percentage error and plot with uncertainty whiskers. Zero prediction has no percentage. No automatic model-uncertainty estimate. | [Calibration and errors](../Tests/NotebookTests.swift), [CSV](../Tests/parse_tables.py) |
| 30 | Challenges | Native | Light span and Loaded arm use fixed grids and a disclosed mass score. Reproducible locally. No service, rankings or fabricated competitors. | [Independent reproduction](../Tests/challenges.py), [score tests](../Tests/SearchTests.swift) |

## Productivity

| # | Tool | Status | Working scope and boundary | Evidence |
|---|---|---|---|---|
| 31 | Bill of materials | Native | Group by source ID. Expand pattern counts, include hidden production parts, exclude active construction tools. Unit and total mass in app, CSV and report. | [Inventory](../Tests/TableTests.swift), [PDF](../Tests/PDFTests.swift) |
| 32 | Drawings | Scoped | A3 vector front, top and right views at common scale, visible lines, mesh dimensions, component hole inputs and wrapped annotations. No GD&T, tolerances or fabrication approval. | [Occlusion and orientation](../Tests/ProjectionTests.swift), [PDF](../Tests/PDFTests.swift) |
| 33 | Geometry export | Mixed | Native binary STL and text OBJ in mm. Optional STEP through OCCT with re-import, solid-count and volume checks. Export a source or the production assembly. Trusses have mesh export only. | [Mesh tests](../Tests/MeshExportTests.swift), [interchange](../Tests/interchange.py) |
| 34 | Data and reports | Native | Three standalone study PDFs with CSV and JSON, an engineering PDF with revision IDs on each page, JSON and Markdown requirement reports and five CSVs for BOM, static study, notebook, variants and configured sweep. A3 drawing and A4 engineering report PDFs with local preview and text alternative. | [Table parsing](../Tests/parse_tables.py), [native exports](../Tools/EntryDocuments.swift) |
| 35 | Local project | Native | Version 1, 2 and 3 JSON, validation, atomic saves, single-window draft recovery and detached restore. Open rejects malformed, unsupported or unbuildable replacements. No multi-user merge. | [Format](Format.md), [corruption](../Tests/StoreTests.swift), [recovery](../Tools/EntryOffline.swift) |
| 36 | Engineering extensions | Scoped | Typed compiled-in read-only tools. Two examples calculate mass by material and check strain energy against applied work. No third-party binary loader or script execution. | [Registry](../Sources/Extensions/EngineeringTools.swift), [tests](../Tests/ExtensionTests.swift) |
| 37 | Lessons | Native | Predict, vary depth and load, follow the equations, open a study, compare designs or enter a reading. Separate truss, gantry, evidence and controls pages. No classroom learning outcomes have been measured. | [Lesson tests](../Tests/LessonTests.swift), [guided path](../Tools/EntryAccess.swift) |

## Further engineering

An iPad interface and file adapter, independent human accessibility evaluation, broader CAD reference cases, physical specimen validation and additional element formulations remain future work. The next version should keep the existing solver gates and evidence labels. See the [engineering roadmap](Roadmap.md).
