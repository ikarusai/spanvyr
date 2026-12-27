# Contributing to IKARUS SPANVYR

Fork the repository, branch from `main` and open a focused pull request. Contributions are submitted under the [Apache License 2.0](LICENSE). Use only work you have the right to contribute. Disclose AI assistance, original sources, third-party terms and the checks you actually ran.

1. Start with the [developer guide](Docs/Developer.md). Keep geometry, simulation, verification and reports on the same model revision. Update the format reference for any persisted field.
2. Supply a small synthetic failing project and a test independent of the production formula. Give units, sign convention, assumptions, tolerance, provenance and unsupported cases. Never present simulated readings as measurements.
3. Run `Tools/ci.sh`, `Tools/test.sh --cpu` and affected native suites. Run the [quality checks](Docs/Developer.md) for tooling changes. Use the full optimized verification on a supported interactive Mac for release work.
4. Review the diff and generated artifacts. Remove personal paths, private models, unrelated repos and local build products. Include meaningful alt text for media. Keep secrets out of issue trackers. Follow the [security policy](SECURITY.md).
