# Asset provenance and rights review

| Asset | Provenance | Review boundary |
|---|---|---|
| App icon | [Icon generator](../Tools/Icon.swift) draws a two-tone V from sloping members and a burgundy inset on a neutral plate. Run `xcrun swift Tools/Icon.swift` on macOS to generate ten icon sizes with AppKit and iconutil. | New AI-assisted geometric artwork for this project. No historical icon, external art, symbol or font was used as a logo. |
| Header | [BrandMark](../Sources/UI/Style.swift) draws the same design in a SwiftUI Canvas. The [header](../Sources/UI/StudioRoot.swift) uses runtime system typography. | Project names and marks remain separate from the copyright license. |
| Screens and video | [Native harness](../Tools/EntryCheck.swift) records only the tested window. [Demo](../Tools/EntryDemo.swift) uses real native controls, programmatic camera changes and probes. Captions summarize simulated results. | The examples use generated engineering geometry. macOS controls, fonts and system symbols appear in context. Platform artwork retains its own terms. There is no desktop recording, third-party stock, music, microphone track or font package. |
| Geometry, tables and reports | The CLI regenerated the projects, meshes, reports and configuration data from the eight earlier examples. The ASCII DXF is a single profile fixture. The simulated review contains four synthetic readings. | Original examples are distributed with the source. Generated PDFs include embedded subsets for document display and printing. No font files are distributed separately. |

The icon generator SHA-256 is `5c93be6c6f41e508e990ba3578baf9c94400c1705daa29f9638e251e6c5e36e4`. The reviewed ICNS SHA-256 is `f2d7f9a62442cd6e46278cfdaf7c4749e7ba4dd576a860a68479992ded97a1e5`. Tool versions can change encoded bytes. The source commit preserves the reviewed outputs.

This is evidence of origin. It cannot establish title, exclusivity, trademark availability or copyright eligibility. The [SBOM](../SBOM.cdx.json) and [dependency notes](Dependencies.md) cover external software.

## PDF font check

The [macOS Tahoe license](https://www.apple.com/legal/sla/docs/macOSTahoe.pdf) conditions embedding on the restrictions accompanying each font. Inspection of the example PDFs identified Helvetica Neue regular, medium and bold and Menlo regular. The corresponding installed faces all had OS/2 fsType 0x0000 with no restricted embedding or no-subsetting bit. See the [OpenType flags](https://learn.microsoft.com/en-gb/typography/opentype/spec/os2). This finding concerns document embedding only. The Apache license does not cover the typefaces.
