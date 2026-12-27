# Release notes

## IKARUS SPANVYR · Engineering Studio 0.5.0

Source release [v0.5.0](https://github.com/ikarusai/spanvyr/releases/tag/v0.5.0).

- Simplify the design table and component list for Swift 6.4 compatibility.
- Model a design, change linked dimensions in Code, simulate supported members and run repeatable design requirements against a frozen revision.
- Compare saved configurations, independent load envelopes, interference and sampled design trade-offs. Two walkthroughs show the adjustable gantry and beam fixture.
- Compare revisions with `spanvyr diff CURRENT --against PREVIOUS` or Python `current.diff(previous)`. Review inputs, component changes, calculated mass, center and checks side by side.
- Open earlier STRUCTURA JSON projects through the [migration path](Docs/Format.md). New projects use .spanvyr. The SDK namespace and local executable are both spanvyr. The app has a separate bundle identifier, recovery directory, header and geometric icon.
- Reject symlinks and nonregular input files, bound JSON depth, and create SDK output only after a complete private write. Preserve source documents during regeneration.

The source archive includes the [Apache License 2.0](LICENSE) and [notice](NOTICE). [Limitations](Docs/Verification.md) cover tested hardware, kernel requirements and distribution. The optional external kernel supports specified CAD operations. No general-purpose 3D stress analysis, real test data or certified rating is included.
