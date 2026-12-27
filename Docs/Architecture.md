# SPANVYR architecture

## Design intent

A project is the source of truth for the 3D view, studies, notebook and documents. A component is a source with an ID. A scene body places that source once. A study applies to a single eligible source in local coordinates. A saved trial or design takes its own copy of the input parameters. These distinctions allow a learner to change the current model without rewriting prior evidence.

See the [trust boundary review](Audit.md) and [verification record](Verification.md). The current build compiles one Swift module. Directories separate responsibilities and tests at source level. There are no independently versioned binary frameworks.

```text
StudioApp → StudioRoot and five modes → StudioStore
                                                 │
                             draft edit → validated Project
                                          │              │
                    placement and features              inputs
                                          │              │
                       native geometry or OCCT          Study
                                          │              │
                                  placed Scene      signed results
                                    │    │             │      │
                                 picking │          plots     field mesh
                                         │                    │
                                 undeformed model           Metal
                                    │        │
                                inventory    OutputSnapshot → PDF / CSV / STL / OBJ / STEP
                                    │
                          local read-only engineering tools
```

## Source map

| Directory | Responsibility | Key entry points |
|---|---|---|
| [Core](../Sources/Core/) | SI dimensions, transforms, materials, sample definitions, document validation and history | [Project](../Sources/Core/Project.swift), [Part](../Sources/Core/Part.swift), [Section](../Sources/Core/Section.swift), [RecoveryJournal](../Sources/Core/Recovery.swift) |
| [Geometry](../Sources/Geometry/) | Regeneration, sketches, mass properties, assembly frames, patterns, tessellation, picking, cuts | [Scene.evaluate](../Sources/Geometry/Scene.swift), [Assembly](../Sources/Geometry/Assembly.swift), [SolidPlan](../Sources/Geometry/SolidKernel.swift) |
| [Bridge](../Bridge/Kernel.py) | One-shot geometry-only request to the optional installed solid kernel | Local interpreter, temporary input and result files |
| [Analysis](../Sources/Analysis/) | Beam theory, Hermite elements, axial trusses, grids, calibration and lessons | [BeamSolution](../Sources/Analysis/Beam.swift), [BeamElements](../Sources/Analysis/BeamElements.swift), [TrussSolution](../Sources/Analysis/Truss.swift) |
| [Rendering](../Sources/Rendering/) | Projection, inverse rays, display fields, batch construction, shader source and Metal rendering | [StudyScene](../Sources/Rendering/StudyScene.swift), [MetalEngine](../Sources/Rendering/MetalEngine.swift) |
| [Documents](../Sources/Documents/) | Frozen inventory, drawing visibility, page layout, mesh and numeric exporters | [OutputSnapshot](../Sources/Documents/Inventory.swift), [generate](../Sources/Documents/Output.swift) |
| [Extensions](../Sources/Extensions/EngineeringTools.swift) | Trusted compiled-in tools accepting immutable typed values | EngineeringTool and ToolRegistry |
| [App](../Sources/App/) | SwiftUI entry, command routing, model transactions, async work, files and recovery | [StudioApp](../Sources/App/StudioApp.swift), [StudioStore](../Sources/App/StudioStore.swift) |
| [UI](../Sources/UI/) | Inspector composition, native controls, viewport events, diagrams, notebook and preview | [StudioRoot](../Sources/UI/StudioRoot.swift), [Surface](../Sources/UI/Surface.swift), [PDFPreview](../Sources/UI/PDFPreview.swift) |
| [Tests](../Tests/) and [Tools](../Tools/) | Standalone Swift suite, independent reference programs, entry-point checks and packaging | [Verification instructions](Verification.md) |

## IDE layer

The five primary modes use the same store and selection, even when picking a part with no applicable solver. Assembly is a Design view. Search, comparison and the notebook are Verify views. Code uses the same inspector, Metal scene and history transactions as Design. Its bounded [parameter parser](../Sources/Core/ParameterCode.swift) accepts numeric assignments. It never invokes Python. A short idle period closes the undo group.

[Verification](../Sources/Analysis/Verification.swift) uses undeformed, committed component geometry. The report embeds the input project and hashes canonical bytes. A missing component or a test outside its domain has no actual value. The CLI regenerates the scene before running checks or producing a mesh. The SDK and MCP server send snapshots through that CLI. [Proposals](../Sources/Core/Proposal.swift) contain one dimension and the base revision. The approval dialog recomputes the change from the current project.

[GitFile and RevisionDiff](../Sources/Core/Revision.swift) read local Git objects in response to an explicit command and compare snapshots by component ID. Rendering colours are applied to temporary body copies. The working scene, undo history and saved file remain unchanged. For command examples and limitations see [Developer](Developer.md).

## Linked projects and repeatable studies

[ParameterBook](../Sources/Core/Parameters.swift) stores independent numeric inputs, derived expressions, field targets and saved sets of literals. It resolves the graph before writing any geometry. Each assignment converts mm into a part dimension or a local translation in metres. Validation checks conflicts with locked components, field eligibility, saved commitments and references. The app and CLI rebuild a complete candidate before replacing the current document. A failed edit leaves the previous revision intact.

[LoadEnvelope](../Sources/Analysis/LoadEnvelope.swift) reuses the existing analytical solver for each factored input. The native plot and PDF share the same sampled curves. Requirements read each solver's critical values directly. [FitAudit](../Sources/Analysis/FitAudit.swift) compares production bodies independently of viewport visibility and selects direct geometry, conservative interval bounds or one batched kernel request. Inspection highlights and isolated views use temporary scenes.

[DesignStudy](../Sources/Analysis/DesignStudy.swift) rebuilds each row from the original project. A regenerated scene supplies its mass, checks and optional fit summary. The result stores a base fingerprint and one fingerprint for each built candidate. Applying a result verifies both model identities. [WorkbenchStore](../Sources/App/WorkbenchStore.swift) cancels obsolete tasks and discards late results by job token. Named views are document edits. Pan, orbit, temporary isolation, filters and restoring a view stay outside model history.

[StudyPages](../Sources/Documents/StudyPages.swift) draws vector tables, sections and plots into the same CoreGraphics writer as the engineering report. All study outputs are generated locally. JSON includes the complete structured result, CSV supports tabular analysis, and each PDF page identifies the frozen revision.

## A change in depth

1. An AppKit field exposes a quantity and unit. Return commits a decimal. Escape abandons the draft. A local AppKit undo stack serves the active editor. The view converts mm to metres before asking the store to edit a specific part ID.
2. The main-actor store edits a value snapshot, checks locks, validates the document and resolves references. Part order in the file stays stable. The placement traversal visits parents and Boolean operands first. Cycles and missing links stop the transaction.
3. A rigid child follows its parent datum. A hinge adds rotation and a slider adds translation. A world-coordinate edit is converted back to the stored child pose. Pattern instances are generated after primary placement. A bounds alignment checks the actual residual between the two regenerated primary meshes along the chosen axis. Residuals over 10⁻⁹ m reject the edit, including cases where a joint carries the target along with the source. This checks the software operation on the mesh, independent of manufacturing tolerances. Geometry from the last scene is reused when its inputs match.
4. A simple member rebuilds locally. Advanced solids derive a data-only plan that includes the tools in target-local coordinates. A changed plan goes to a background job. The app accepts a result only for the current request and original project. Rejected operations leave the last scene intact.
5. Project file commands finish field editing first. A pending rebuild blocks a stale save. Cancel keeps the current state. On Save or Discard, Open reads the proposed file again so a same-path save cannot restore obsolete bytes.
6. A successful change installs a new scene, recalculates the study, clears obsolete probe measurements and saves a recovery snapshot. Gestures and drawing annotation edits coalesce into a single history action, with backup when the group closes. Undo holds up to 60 prior states, including the solid cache needed to restore them.
7. Search results are keyed by complete beam input and grid. A new key cancels the previous calculation. A changing beam or selection clears an unfinished measurement draft. A completed record retains the original geometry, material, loading, calibration and source.
8. The inspector, plot, report and export read the committed values. Results may be unavailable even when the geometry is editable. A disconnected truss can be drawn and repaired while its stress output is disabled.

### Document and draft identity

Studio compares existing file identifiers and resolves linked parent directories for new destinations. A temporary draft cannot become the active project through Open or Save As. Before a generated export replaces a file, the store checks its target again. The recovery journal holds the actual bytes accepted on restore or written by this session. It only clears a matching regular file. An edit preserves a changed draft under a separate filename and refuses to replace a directory or link. These checks reduce accidental loss in a single-session workflow. They provide no lock against simultaneous writers. See the [format guide](Format.md) and [store tests](../Tests/StoreTests.swift).

## Geometry protocol and limits

The native path computes analytic masses for primitives and prismatic beam sections. Sketch primitives are reduced to one closed, oriented polygon, with at most 96 chords per circle. Direction and length constraints reference earlier entities. Closure fixes the final endpoints. The same contour is measured, triangulated and sent to the kernel. This is a sequential construction system. It has no simultaneous nonlinear constraint solver.

The bridge is a subprocess with a fixed local interpreter and script, an isolated Python environment, an empty temporary home and a private working directory. A versioned JSON plan contains IDs, dimensions, profile points, operations, relative placements and optional output instances. The bridge converts SI metres to mm, validates one connected closed solid after each operation, then returns the properties and display mesh in SI. A separate STEP request reopens the generated compound. The app compares restored solid count and volume with the undeformed model. Project strings never become commands.

The native adapter limits request size to 8 MiB, the result JSON to 36 MiB and the STEP file to 100 MiB. Timeouts are 22 seconds for rebuilds and 45 seconds for STEP. A cancelled process is terminated and any late completion ignored. The bridge checks at most 90,000 triangles per returned solid and 150,000 across its returned meshes. Studio separately checks mesh closure, handedness and agreement of mesh volume and surface with the kernel within 3.5%. That tolerance screens tessellation errors. It does not imply a manufacturing tolerance.

## Rendering and interaction

The CPU uses double-precision SI values. The renderer rebases vertices around the scene centre before converting to floats. A generation, selection and render-mode key controls GPU buffer reuse. Camera motion updates uniforms. A depth map supplies shadows. The colour pass uses up to four samples and resolves into a local bitmap. AppKit presents the bitmap, while SwiftUI overlays axes, labels, supports and plots. Readback is synchronous. Images are limited to 4,096 pixels on one side and roughly six megapixels. A drag can use lower backing resolution until release.

A camera lens supplies both projection and inverse rays. The viewport picks the closest visible accepted triangle in each local frame. A cut removes the same side for rendering and picking. Beam display vertices carry their undeformed span fractions. The triangle intersection returns three barycentric weights, which interpolate these fractions even on a magnified, rotated flange. The shear field changes its incoming triangle colours at a point force without breaking the closed mesh. Truss studies also project the displayed joints and bars for selection. Isolated joints have markers with no fictitious rod mass. Typed placements, reference-point measurement, labelled controls and keyboard menus cover the interaction paths described in the [quick start](StartHere.md).

The deformation is a scaled display of a static solution. It never changes the local geometry in the production scene. Mesh diagnostics describe the triangulated surface. The mathematically separate beam finite elements are one-dimensional intervals. See [Mechanics](Mechanics.md) for conventions, assumptions and benchmark values.

## Drawings, data and extensions

Every export receives an immutable view of the committed document. The geometry scope can be one unplaced production part or all placed production instances. Hidden production parts still count. Active Boolean tools are construction data. A bill groups instances by source ID. The report uses the project inventory and selected study. The CSVs expose numerical quantities in SI, even when the display uses mm or MPa.

The three drawing views share the same centre and scale. Projected triangles are indexed by bounds. Front edges, silhouettes and creases over 25° are clipped against nearer triangles before vector strokes are emitted. Work budgets cap occlusion queries and line counts. Curves keep the faceting of the display mesh. Annotations wrap onto additional sheets. The screen preview renders the generated PDF and provides extracted text as an alternative.

To add a compiled-in engineering tool, implement `EngineeringTool` with a stable unique key, a title and a throwing `evaluate(_ input: ToolInput)`. Return labelled quantities plus an explanation. Add it to `ToolRegistry.standard` and cover a hand calculation and unsupported input in [ExtensionTests](../Tests/ExtensionTests.swift). The two examples are mass by material and strain-energy balance. The registry does not load external binaries or execute project content.

## Future iPad boundary

The data structures, numerical kernels, sketches and most geometry have no dependency on AppKit. A future iPad target would need a UIKit or SwiftUI surface, touch and Pencil gesture design, a compact inspector, platform document pickers and a new preview adapter. The optional FreeCAD subprocess is Mac-only. A native-only edition should retain clear missing-kernel messages. A new on-device solid kernel would need its own compatibility, licensing and numerical review. No iPad build is included here.
