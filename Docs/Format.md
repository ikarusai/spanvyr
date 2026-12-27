# Local project formats 1, 2 and 3

IKARUS SPANVYR 0.5 reads and writes one UTF-8 JSON file with the extension `.spanvyr` and type `ai.ikarus.spanvyr.project`. The version in the document is independent of the app version. The canonical encoder sorts keys and pretty-prints. Ordering within arrays is meaningful. Start with the complete [EPQ coupon](../Examples/EPQ%20coupon.spanvyr) or [design review](../Examples/Design%20review%20-%20simulated%20trials.spanvyr). The [Swift types](../Sources/Core/Project.swift) and the fixture round trips define this version.

## Move an existing project

The file extension changed from `.structura` to `.spanvyr`. The data model stayed compatible. Use File → Open, select the original, then Save. The app prompts for a new destination on legacy files. The CLI and SDK use the same decoder regardless of suffix. Personal recovery drafts stay in their previous app directory. Open a copy explicitly if needed.

```sh
Tools/cli.sh
PYTHONPATH=SDK python3 -B - <<'PYTHON'
from spanvyr import Project
old = Project.open("original.structura")
old.save("converted.spanvyr")
assert old.verify().revision == Project.open("converted.spanvyr").verify().revision
PYTHON
```

Use your own paths. Save and export refuse existing SDK destinations. The [migration tests](../Tests/release.py) exercise three legacy schema versions and verify that the original bytes and canonical revisions survive. For existing scripts replace `from structura` with `from spanvyr`, rebuild the CLI as `Build/spanvyr`, and repoint your stdio client to this checkout. There is no global installation or background migration.

## Smallest useful blank file

```json
{
  "version": 1,
  "id": "9FA8E9AC-54C1-4018-97AD-4DF0F848E230",
  "title": "Untitled",
  "parts": [],
  "note": ""
}
```

A file must be local, regular, nonempty and at most 8 MiB. Keys are case-sensitive and must occur only once per object. Repeated keys are rejected, including equivalent JSON escapes. Use finite JSON numbers, explicit booleans and UUID strings. Vectors are two- or three-number arrays. Optional properties can be absent. Unknown non-null fields and inconsistent parameter sources fail validation. Optional nulls are treated as absent. An unsupported version fails before the contents replace the active document. There is no automatic migration of earlier lab notebooks.

Except for named formulas, explicit display fields and check limits, physical quantities use metres, kilograms, seconds, newtons, pascals and radians. Force per length is N/m, moment is N·m and material density is kg/m³. Station fractions and engineering strain are dimensionless. The app converts units at its display and interchange boundaries.

## Project fields

| Key | Contents |
|---|---|
| `version`, `id`, `title` | Integer 1, 2 or 3, document UUID and a visible name up to 160 UTF-8 bytes. |
| `parts` | Ordered array of up to 200 sources. IDs must be unique. Display order need not be dependency order. |
| `note` | Drawing and report annotation. Up to 2,000 UTF-8 bytes. Tabs and line breaks are accepted. |
| `settings` | Optional [search grid](../Sources/Analysis/Optimization.swift). Default parameters apply when omitted. |
| `savedVariants` | Up to 24 named input snapshots, each with a distinct ID. |
| `observations` | Up to 250 [notebook records](../Sources/Analysis/Notebook.swift), each with a distinct ID. |

The final two arrays are omitted when empty. Other name fields, including group and specimen, require visible text without control characters and allow up to 80 UTF-8 bytes. The file contains no executable extensions, embedded binaries, external model references or script paths.

## Project version 2

The earlier app understands format 1. A legacy project keeps that version until it uses a requirement list, parameter source, sketch construction points, imported raw row or multi-material grid. The IDE upgrades the file to version 2 on that transaction. Undo can restore the old version. Early IDE snapshots that used the new fields with version 1 upgrade on load. Keep an original before saving across versions.

* `requirements` holds up to 128 unique test names. Each rule has an `id`, component UUID `part`, `metric`, `expected` and nonnegative absolute `tolerance`. Length, width, height, mass and absolute peak deflection are upper limits. Mass uses grams. Other values use millimetres. Clearance uses a lower limit and a distinct component UUID in `other`. Hole diameter and local coordinates use equality within tolerance and specify a feature UUID and axis. U and V use the remaining local axes in XYZ order. For a Y bore they are X and Z. The metrics `assemblyX`, `assemblyY` and `assemblyZ` are maximum overall spans in mm. Use the project UUID for `part`. They include hidden production instances, rotated sources and pattern copies. The solver projects analytic primitives onto the requested world axis. An assembly with no production geometry, sketches, trusses or active kernel operations has no supported analytic envelope. See [the fixture](../Examples/Beam%20fixture.spanvyr).
* `sketch.construction` is an optional list of up to 64 reference points in local XY metres within 5 m of the origin. These points provide snap locations. They add no boundary, area or volume.
* `parameterCode` is an optional bounded string on the component. The safe assignment parser checks agreement with numeric fields. Numeric model values drive geometry. The editor regenerates the literals if a visual change conflicts with the source.
* `settings.materials` stores one to six distinct complete material inputs. Omit this array to use the beam’s own material. Each additional material multiplies the grid count.
* `observations[].originalRow` preserves the numeric input line, including trailing decimal zeros, independently of normalized SI values. The importer accepts the five-column CSV header in [Start Here](StartHere.md). Each observation keeps the selected provenance and a frozen copy of the beam load, dimensions and material. Row separators, header and filename are outside the record. Keep the original file for archival use.

Reports use a SHA-256 revision of the native sorted, pretty-printed project bytes. It includes IDs, observations, archived variants and code. It differs from a Git commit hash and from a hash of arbitrarily formatted source JSON. A JSON report contains a full input snapshot and shared solver version. Missing beam loads use the report’s default case. Compare like inputs and retain the tool version with the evidence.

## Project version 3

New projects continue to use the earliest format their data needs. A transaction introducing a parameter book, named view, extra beam case or envelope requirement upgrades to 3. Existing version 3 files retain it on later edits. The 0.4 app cannot open version 3. Use Save As for a separate copy.

* `parameters` stores `variables` (up to 64 name and expression pairs), `links` (up to 256) and `presets` (up to 24). All three arrays are present in a standalone parameter book. Names are unique, case-sensitive ASCII identifiers of up to 36 characters. Each expression is at most 512 bytes. Literals and derived numbers must be finite with absolute value at most 10¹².
* Optional `parameters.program` holds custom UTF-8 project assignments, at most 96 KiB, including comments and spacing. Each variable must be assigned exactly once with its `p_` prefix. Every reference must point to a preceding assignment. The parser removes prefixes and compares the resulting formulas with `variables`. A stale program fails validation. The default representation omits this field and generates assignments in dependency order. Compatible value edits update the stored source. Changing the set of names or invalidating the assignment order regenerates it.
* A link consists of a source part UUID, `field` and `expression`. Supported targets are `length_mm`, `width_mm`, `height_mm`, `radius_mm`, `wall_mm` and the local origin fields `x_mm`, `y_mm`, `z_mm`. The part and profile must support the field. Each target occurs at most once. File validation compares SI values with the evaluated results. A mismatched model is rejected. Use the configure command to regenerate linked values.
* A preset stores `name` and `inputs`, a dictionary of literal input names to numbers. Derived formulas are shared by all presets. A saved preset with a different set of inputs remains readable, but cannot be applied until the inputs match.
* `views` holds up to 24 unique camera names and `camera` records. Each stores angles in radians, world target and coverage in metres, zoom and the perspective flag. Saving a view changes the revision. Restoring a view only changes the live camera.
* A beam’s `loadCases` is a list of up to 16 additional records. Each has `name`, `load` using the primary beam case schema, and `factor` in (0, 100]. `Primary` is reserved. Each name allows 48 UTF-8 bytes. Unsupported feature geometry cannot produce an envelope result. The nominal limits `caseTravel` in mm and `caseStress` in MPa use the largest absolute peak of all cases, including Primary.
* Inspection highlights, isolation, study results and temporary filters are transient. Study JSON retains the source and sample revisions separately from the document.

See the [adjustable gantry](../Examples/Adjustable%20gantry.spanvyr) for a complete example.

## Component fields

Each [Part](../Sources/Core/Part.swift) includes `id`, `name`, `group`, `kind`, `size`, `pose`, `material`, `finish`, `hidden` and `locked`. The remaining fields in this section are optional unless required by the component kind.

* `kind` is one of `block`, `plate`, `beam`, `cylinder`, `sphere`, `cone`, `tube`, `sketch` and `truss`. A cube is a block with three equal dimensions.
* `size` always stores `length`, `width`, `height`, `radius`, `wall` and `profile`, even where some fields are inactive. Every dimension must be 0.00001–10 m. Rectangular dimensions are X length, Z width and Y height. Turned shapes use the Y axis. A sketch uses width for its Z depth. A truss uses radius for every rod. Beam profiles are `solid`, `box` and `iBeam`. Tube and hollow sections must retain at least 0.000001 m of internal clearance.
* `pose` contains `origin` and `angles`, both XYZ triples. Apply X, then Y, then Z rotation, then translation. The limits are ±1,000 m and ±20π rad per component. An attached pose is relative to the joint driver.
* `material` stores `name`, `density` (1–50,000), `modulus` (10⁵–2×10¹²), `poisson` (strictly between −1 and 0.5) and `limit` (10³–5×10¹⁰). The embedded values govern calculations even if the name matches a preset. `finish` only controls colour. See [Material and Finish](../Sources/Core/Material.swift).
* `hidden` affects the viewport. `locked` blocks direct component editing. Placement still follows a moving parent. Hidden production items remain in inventory and assembly exports.

### Sketches and solids

A `sketch` part requires `sketch.entities` with 1–96 [ordered elements](../Sources/Geometry/Sketch.swift). Every element stores `id`, `kind`, `start`, `end`, `rise`, `sides`, `joinPrevious`, `closesLoop`, `direction`, `reverse` and `sameLength`. The optional `reference` refers to an earlier element by UUID. The optional `fixedLength` sets the chord length. Equal and fixed length are mutually exclusive. Direction is `Free`, `Horizontal`, `Vertical`, `Parallel` or `Perpendicular`. Parallel and perpendicular need a reference.

A single `Rectangle` uses opposite corners. A `Circle` or `Polygon` uses a centre and a point on its rim. A chain uses `Line` and `Arc`, with positive rise to the left of the directed chord. The final joining edge can close the chain. Only a single simple closed contour within 5 m of the origin is accepted. The resolved polygon has 3–512 vertices. Circles use 96 chords. A regular polygon has 3–32 sides.

`form` stores `kind`, `angle`, `radius` and `scale`. A missing form means `extrude`, centred about the XY plane. `loft` joins the original profile to a copy scaled by 0.05–8 about its centroid. `revolve` offsets the profile along X by radius and rotates around Y by 1–360°. `sweep` follows a circular YZ arc, starting along +Z, through 1–180°.

`features` is an array of at most 24 [ordered operations](../Sources/Geometry/Features.swift). Each has a distinct `id` in its stack, `kind`, `axis` (`X`, `Y` or `Z`), `amount`, `offset`, `allEdges` and `suppressed`. A `hole` uses a through-cylinder. Its amount is the radius and its centre pair is YZ, XZ or XY for axes X, Y or Z. A `fillet` or `chamfer` operates on straight edges parallel to the axis or all edges. A `shell` removes the outermost matching positive-facing planar face and offsets inward. A `union`, `subtract` or `intersect` requires `operand`, a source UUID. A referenced, active tool is excluded from production counts. Suppressed links still have to resolve.

Advanced forms and active features require the external kernel on reopen. Each step must leave one valid connected solid. The app saves parameters and regenerates geometry. A beam with active detail features is ineligible for the uniform-beam study.

### Assemblies

[Joint and pattern definitions](../Sources/Geometry/Assembly.swift) use exact enum strings. A `joint` stores `parent`, `kind` (`Rigid`, `Hinge`, `Slider`), `axis`, `parentAnchor`, `childAnchor` and `value`. Anchor names are `Origin`, `−X`, `+X`, `−Y`, `+Y`, `−Z` and `+Z`. The minus is U+2212. Sketches and trusses use the origin. Datums use nominal envelopes. Apply the parent frame, parent anchor, axis motion, local pose and negative child anchor in that order. Hinge value is radians and slider value is metres.

A `pattern` stores `kind` (`Linear`, `Circular`, `Mirror`), `axis`, `count`, `pitch`, `step` and `pivot`. Linear and circular patterns have 2–32 instances including the source. The mirror produces the source and one reflection across a world plane through the pivot. Patterns apply to one placed source. A Boolean operand cannot be a patterned part or truss. The combined placement and operation graph must be acyclic. The [scene evaluator](../Sources/Geometry/Scene.swift) limits regeneration to 500 instances and 240,000 triangles.

### Studies and evidence

* A beam's `load` contains `support` (`cantilever` or `simple`), `force`, `fraction`, `distributed` and `couple`. Defaults are a fixed end and a 10 N downward tip load with no distributed force or end couple. The station is in [0,1]. Positive beam force and line load point down. Positive couple is clockwise. The absolute limit of each load input is 10⁶ in its corresponding SI unit.
* A `truss` component requires `truss.nodes` (2–80) and `truss.bars` (1–240). Nodes store `point`, `load` and `support`. Both vectors are XY pairs, with positive Y up. Supports are `Free`, `Pin`, `Roller · X fixed` and `Roller · Y fixed`. Bars store zero-based indices `a` and `b`. Duplicate bars and lengths below 0.00001 m fail validation. A partly built graph can be saved even if equilibrium cannot yet be solved.
* Grid settings contain `width`, `height` and `wall` with `min`, `max` and `step`, an optional `profile`, `maxDisplacement`, `maxStress`, `maxMass` and `minStiffness`. The limit is 100 values per axis and 15,000 candidates in total. Invalid sections in a mixed sweep are exported with their inputs, a rejection reason and blank numerical results. If no section can be built, the search reports an error. Search feasibility reflects grid limits. Rerun the project requirements after applying a candidate.
* Saved variants contain `id`, `name`, `input` and optionally `challenge` (`Light span` or `Loaded arm`). Challenge membership and feasibility are validated on load. Every `input` embeds a complete beam `size`, `material` and `load`.
* An observation stores `id`, `name`, `specimen`, `source` (`manual` or `simulated`), `input`, `station`, `raw` and `instrument`. Station is a fraction of span. The instrument holds `zero`, positive `gain` and a nonnegative absolute `bound` in calibrated metres. Raw and zero are signed metres. Calibration is (raw − zero) × gain. The source label records the input path. It cannot authenticate a measurement. Predictions, error and percentages are recomputed from each embedded input. See [Mechanics](Mechanics.md).

## Save, reopen and recovery

The app validates a complete replacement before installing it. Open checks the proposed file, allows the pending save decision, then reads the final contents. Regeneration can still fail or be cancelled. The previous project remains available. Saving uses atomic replacement. Keep separate named revisions for long-term work.

The single window uses one recovery file at `~/Library/Application Support/ai.ikarus.spanvyr/Recovery.spanvyr`. Committed edits write this snapshot. Grouped changes write when their group ends. Restart opens a recovered document as a detached, modified copy. Use **Save As** to choose a permanent file. Studio reserves the temporary path. Open and Save As reject it, including an alternate name for the same file or a path through a linked directory. Use a different folder for a permanent project. A file named `Previous-<UUID>.spanvyr` can be opened normally.

After a successful save or discard, Studio clears a regular draft only if its bytes still match the session’s last written or restored copy. A changed or unreadable draft stays in place. If a new edit needs that path, Studio moves an unowned regular file to `Previous-<UUID>.spanvyr` first. A folder or symbolic link in the draft slot is left untouched. If automatic recovery writes fail, use **Save As** elsewhere. Exports check their destination against the open file and the recovery file before generation and again before writing.

The mechanism covers committed project edits. Unsaved text in active fields, open sketch drafts, the current camera outside named views, display deformation, undo history, temporary filters, viewport measurements and unfinished calculations are transient. This single-user prototype has no concurrent editing or automatic backup service. Use one instance at a time. Trials remain plain text on the Mac. Share only data you have permission to share.
