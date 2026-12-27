# IKARUS SPANVYR 0.5.0 · Engineering Studio

Build with `python3 -B Tools/build.py` from the source root, then open **IKARUS SPANVYR.app**. The deployment target is macOS 14. Testing covered Apple silicon on macOS 26.7.3. This local build uses an ad hoc signature and has no Apple notarization. The native examples run offline. Solid features and STEP need the optional FreeCAD installation described in Dependencies.md.

Older .structura documents open through File → Open. Save prompts for a new .spanvyr copy. A file can contain notes and observations. Review them before sharing a project or its reports.

## Inspect the adjustable gantry

Open **File → Example Projects → Adjustable gantry** if a different project is visible. Use Save As for a working copy. The graduation cap opens Studio lessons, including a Gantry guide.

1. Select **Crossbeam**. Press **⌘9** to see which dimensions and positions use each formula. For example, changing `span` moves both stands, the carriage and the base in a single undoable edit. Undo to restore 320 mm.
2. Press **⌥⌘R**. Interference finds two guide overlaps across 210 pairs. **Isolate pair** highlights one pair. **Section detail** shows the 1 mm intrusion and the 720 mm³ of shared material.
3. Return to **Parameters** and choose **Compare configurations**. Inspect **Long span** to see the footprint, stress and travel failures. Select **Workshop**, choose **Apply sample** and press **⌘R**. Both guides now have 1.5 mm clearance and all four checks pass.
4. With Crossbeam selected, open **Load cases** using **⌥⌘L**. Inspect peak travel and drag across the plot. A 40 N lift with a 1.25 factor governs at the centre. Predicted travel is 0.501961 mm. The point, distributed and factored loads act independently.
5. Press **⌥⌘Y** for **Design study**. Choose `span`, enter 300 through 340 and set five samples. Run the study. The first three pass, and the 300 mm sample has the lowest modeled mass. Export the table before applying a sample. The ranking considers only the sampled designs.
6. Choose **Export → Report** to preview the project and its calculation inputs. Save the PDF or return to the individual study for JSON, CSV and PDF exports. Interference considers undeformed geometry. Supports may touch at a zero minimum gap. Set a positive minimum only where clearance is required.

## Edit the whole assembly in Code

On a fresh gantry, press **⌘2** and select **Project**. Change `p_running_gap = -1` to `p_running_gap = 1.5`. Both guides move. Press **⌘R** to see four passing checks. In Code, choose **Component** for the selected part's individual fields.

Tab completes a name. Keep all project assignments and refer only to earlier lines. A bad draft leaves the last valid model visible. **Revert** restores the saved assignments for that model. When adding or renaming variables in Parameters, save a source copy if you want to preserve custom code comments.

## Edit the beam fixture in Code

Open **File → Example Projects → Beam fixture**.

1. Press **⌘R**. The 1 mm web and flanges are too flexible under the prescribed 10 N tip load. Click Tip travel to inspect the result.
2. Under Verify, open Optimize and save the starting variant.
3. Press **⌘2** and change the wall line to `part.wall_mm = 1.5`. Or use **⌘1**, enter 1.5 in Geometry → Wall and press Return. A valid edit rebuilds the part. Escape cancels an uncommitted numeric field. Use ⌘Z and ⇧⌘Z for model history.
4. Press **⌘3**. Inspect the load, select a field, and probe the diagram. Deformation is magnified unless True scale is active. The static load is independent of the hanger mass.
5. Press **⌘R** again. Expect 0.984166 mm displacement and 43.3008 g beam mass. Save a second variant in Optimize and choose Compare.
6. Return to Checks and save the JSON or Markdown report. Use **⌘5** for an engineering PDF, a drawing, geometry or data tables. Select Component for an unplaced beam. STL and OBJ are triangulated in mm. STEP needs FreeCAD and carries shape only.

## Navigation

⌘1 Design, ⌘2 Code, ⌘3 Simulation, ⌘4 Verify, ⌘5 Export. Assembly lives in Design. Optimize and Experiment live in Verify. ⌘K finds commands, ⇧⌘G compares revisions, and ⌘, adjusts appearance, scale and motion. Use ⌥⌘1, 2 and 3 for panels. Design → Console shows recent actions and errors.

Drag to orbit, Shift-drag to pan, scroll to zoom, F to frame, P to change projection. Focus the viewport with ⌥⌘V. Select a part in the tree or click it in the view. Select a component with a supported study before running an analysis.

Use **⌥⌘I** to isolate a selected component and restore the previous view. Press **⇧⌘B** to save a camera with the project. Filter the component tree or search the console to narrow long lists. Millimetre fields accept lengths such as `2.5 cm` and `1/4 in`. Shared formulas use plain numbers in mm.

## What gets saved

Projects store committed dimensions, shared formulas, input configurations, load cases, named cameras, features, test rules, search options, saved variants and observations. New data can raise the project format to version 3. Keep a separate copy for older app versions. Study results and temporary filters reset when relevant inputs change.

The live editor accepts numeric Python assignments for the selected part. Tab completes a field. Other code is rejected. Invalid drafts remain outside the model and are discarded on leaving the editor. A visual edit can replace a part expression with a literal. A linked dimension must be changed in Parameters or explicitly unlinked. Save trusted full Python scripts separately.

Experiment accepts numeric CSV in UTF-8. Select Manual only for genuine observations. Choose Simulated for synthetic data. Match the beam, load and material before importing. Use the following exact header and one row per reading.

```csv
station_mm,raw_mm,zero_mm,gain,uncertainty_mm
```

The beam model excludes contact forces, self-weight, material variability, buckling and manufacturing effects. A passing report describes the specified mathematical checks only. Do not rely on it for safety-critical decisions.
