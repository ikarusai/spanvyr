# Reproducing 0.5.0

The reference machine was an Apple M4 Pro running macOS 26.7.3, build 25G342. The tools were Apple Swift 6.3.3, SDK 26.5 and Python 3.9.6. The external FreeCAD 1.1.3 installation used Python 3.11.14 and OCCT 7.8.1. Python 3.12.13 was also used for QA and SDK checks. All tests described here are local.

## Repeat the checks

Run in a trusted source tree on an interactive Mac with Metal and Command Line Tools.

```sh
Tools/ci.sh
Tools/verify.sh --kernel --optimized
python3 -B Tools/package.py
python3 -B Tools/package.py --check
(cd Deliverables && shasum -a 256 -c SHA256SUMS)
Tools/clean.sh
STUDIO_CLEAN_WINDOW=1 Tools/clean.sh Deliverables/IKARUS-SPANVYR-0.5.0-Source.zip
```

The no-argument clean command needs a committed Git tree. With no FreeCAD installation omit `--kernel`. To test native-only operation on a machine that has FreeCAD, use `SPANVYR_DISABLE_KERNEL=1 Tools/ci.sh` and `SPANVYR_DISABLE_KERNEL=1 Tools/test.sh --cpu`. Use [developer checks](Developer.md) separately for lint, type, workflow and dependency audits.

[Selected native output](../Evidence/Checks.txt) records the optimized run that produced the screenshots. [Additional checks](../Evidence/Release.txt) cover migration, revision comparisons, input limits and analytical cross-checks. All numerical programs are internal consistency checks, independent by method. They provide no third-party validation or certification.

| Test | What the result establishes |
|---|---|
| Optimized Swift | 7,196 checks, zero failures, including the local kernel and Metal on a Git checkout. |
| CPU build | The suite omits the kernel flag and GPU checks. The Python 3.12 native-only run in a Git checkout reported 7,119. An extracted source ZIP reports 7,117 because [two checks](../Tests/ReviewTests.swift) require a tracked beam fixture and commit history. Counts overlap. |
| Native windows | Workbench, IDE, primary flow, modeling, accessibility controls, layouts, standalone and recovery. The harness drives the actual SwiftUI entry point with test hooks, an isolated draft and per-process IP denial. Standalone removes the kernel script. |
| Formulas | [Virtual work](../Tests/independent.py) compares 31,104 values at 2,592 beam stations. [Joint equilibrium and unit loads](../Tests/bridge.py) compare 327 truss values for 13 nodes and 23 bars. Vertical reactions are 60 N each, and centre displacement is −0.0738893309 mm. |
| Gantry | 210 instance pairs, three independent load cases, exact overlap volumes, governing case and clearance. [Additional calculations](../Tests/release.py) sum the individual solids, check all five span choices and exercise the inclusive tolerance boundary. |
| Fixture | [Independent section calculations](../Tests/fixture_evidence.py) check the nominal displacement, mass and mesh volume, plus STEP readback when requested. The section table has 2,925 rows, four feasible and three Pareto entries. |
| Interoperation | App, CLI and SDK agree on canonical revision, assignments, units, requirement data, JSON and Markdown for FAIL, PASS and UNSUPPORTED. [Integration tests](../Tests/integrations.py) cover stdio scope, plugin isolation, linked-edit denial and proposal review. |
| Clean source | The package checker compares all tracked files and CRCs. The clean command lets Xcode sandbox its own Swift macros during compilation. It denies IP traffic to the example programs, integrations and CPU tests, then compares 9 fixture, 26 gantry and 12 shared code artifacts byte for byte. The ZIP also rebuilds from its inventory. |

The source packer fixes paths, member order, modes and timestamps, and stores exact bytes without compression. Repacking the same files is deterministic. Regenerating PDF and STEP metadata, video timing, UUIDs for new edits or screenshots can change bytes. Review and freeze those outputs before packaging. The source ZIP adds a generated SourceFiles.txt that lists the tracked files.

## Findings resolved in this candidate

The Python 3.12 negative test initially raised a recursion error while copying an extremely deep list. The SDK now rejects depth above 64 before decoding, including in MCP. Both Python versions passed depth 64, depth 65, quoted delimiter and 5,000-level cases. The first packaging preflight caught a missing dependency guide, and the source path scan caught its own rule. Both checks were corrected and repeated. The private ad hoc Mac build uses `python3 Tools/build.py --release` and `python3 Tools/check_release.py --launch`. Its ZIP stays under Build/Private, separate from the source deliverables.

## Honest limits

The 14.0 deployment target is a compiler setting. No other macOS version, Intel Mac, iPad, Windows or Linux product was tested. The SwiftUI tests exercise labels, navigation, light and dark layouts, larger text and reduced motion. They do not replace human VoiceOver evaluation. See [Actions](https://github.com/ikarusai/spanvyr/actions) for hosted results. The local checks exclude notarization, clean-Mac Gatekeeper testing, physical experiments and third-party engineering review. See [supported methods](Mechanics.md), [capability limits](FeatureMatrix.md) and [security boundaries](Audit.md).
