# Security policy

For the latest release, use [GitHub private vulnerability reporting](https://github.com/ikarusai/spanvyr/security/advisories/new). If the form is unavailable, ask for a private contact without disclosing the issue publicly. Do not open public issues with sensitive files, secrets, exploit details or hazard reports. Send the version, platform, synthetic reproducer, observed impact and expected behavior.

## Work safely

- Build in a trusted checkout and select directories you control. The app has normal user privileges. Do not run tools from a project supplied by a stranger. Open only the JSON file in your own build. Review Git metadata before choosing **Read local Git**.
- Treat project notes, formulas, names, Python files and MCP output as untrusted. Full scripts and registered plugins have your permissions. Inspect their source and run them explicitly. Use the bounded editor for numeric assignments. Disable the kernel with `SPANVYR_DISABLE_KERNEL=1` when inspecting untrusted inputs.
- Keep macOS, Git, Python and optional FreeCAD current. For high-risk files use a disposable, isolated account or VM. The process limits and tests do not establish a sandbox. Reopen original work from a backup if you suspect a corrupt project.
- Save a new file before migration. Avoid shared writable directories, linked parents and simultaneous editors. Recovery covers committed model changes. It cannot protect partially typed fields or media loss.
- Verification JSON includes the input snapshot. Revisions, file history, reports, videos and screenshots can expose model dimensions or observations. Review before sharing. An MCP client may forward tool responses outside the machine.

The [audit](Docs/Audit.md) describes controls and residual risk. Educational predictions cannot establish a safe working load. Invalidate affected outputs after a solver defect and rerun requirements against reviewed inputs.
