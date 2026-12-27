"""Inventory the source build environment and external tools. Run in the QA venv."""
from importlib.metadata import distribution
import json
from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parents[1]
items = []


def record(name, version, role, license_name, source, kind="application", purl=None):
    item = {"type": kind, "bom-ref": name, "name": name, "version": version,
            "scope": "excluded" if role.startswith(("QA", "Build", "CI", "Media")) else "optional",
            "description": role, "licenses": [{"license": {"name": license_name}}],
            "externalReferences": [{"type": "website", "url": source}]}
    if purl:
        item["purl"] = purl
    items.append(item)


record("macOS", "26.7.3", "Platform and system frameworks, installed separately", "Apple Software License Agreement",
       "https://www.apple.com/legal/sla/", "operating-system")
items[0]["scope"] = "required"
record("Apple Swift", "6.3.3", "Build compiler, external", "Apple developer tools terms and Swift upstream runtime exception",
       "https://www.swift.org/legal/license.html")
record("macOS SDK", "26.5", "Build SDK only", "Apple developer agreement", "https://developer.apple.com/support/terms/")
record("Python", "3.9.6", "SDK, MCP and build scripts, external", "PSF-2.0 and component terms", "https://docs.python.org/3/license.html")
record("Git", "2.50.1", "Revision browser, system executable", "GPL-2.0-only and file-specific exceptions",
       "https://github.com/git/git/blob/master/COPYING")
record("FreeCAD", "1.1.3", "Solid geometry and STEP, independent installation", "LGPL-2.1 family, component-specific licenses",
       "https://github.com/FreeCAD/FreeCAD/blob/main/LICENSE")
record("OCCT", "7.8.1", "B-rep library within external FreeCAD", "LGPL-2.1 with OCCT exception",
       "https://github.com/Open-Cascade-SAS/OCCT/blob/V7_8_1/OCCT_LGPL_EXCEPTION.txt", "library")
record("FreeCAD Python", "3.11.14", "Interpreter within external FreeCAD", "PSF-2.0 and component terms", "https://docs.python.org/3/license.html")
record("FFmpeg", "8.1.1", "Media encoding and inspection only", "Build-specific LGPL/GPL terms", "https://ffmpeg.org/legal.html")
record("Gitleaks", "8.30.1", "QA secret scanner", "MIT", "https://github.com/gitleaks/gitleaks")
for action, sha, version in re.findall(r"uses: (actions/[a-z-]+)@([0-9a-f]{40}) # v([0-9.]+)",
                                       (root/".github/workflows/requirements.yml").read_text()):
    record(action, version, "CI only, external action", "MIT", f"https://github.com/{action}/tree/{sha}")
if len(items) != 13:
    raise ValueError("Review changed action pins")
normalized = {"PSFL": "PSF-2.0", "Apache 2.0": "Apache-2.0"}
fallback = {"markdown-it-py": "MIT", "mdurl": "MIT", "pathspec": "MPL-2.0",
            "pip-api": "Apache-2.0", "pip-audit": "Apache-2.0", "tomli-w": "MIT"}
for name, version in re.findall(r"^([\w.-]+)==([^\s]+)", (root/"Tools/qa.txt").read_text(), re.M):
    package = distribution(name)
    meta = package.metadata
    value = fallback.get(name) or meta.get("License-Expression") or meta.get("License", "")
    if package.version != version or not value or len(value) > 100:
        raise ValueError("Check installed metadata for "+name)
    record("PyPI/"+name, version, "QA tool or transitive dependency, separate environment", normalized.get(value, value),
           f"https://pypi.org/project/{name}/{version}/", "library", f"pkg:pypi/{name}@{version}")

bom = {"bomFormat": "CycloneDX", "specVersion": "1.6", "version": 1,
       "metadata": {"component": {"name": "IKARUS SPANVYR", "type": "application", "version": "0.5.0",
                                  "bom-ref": "spanvyr", "licenses": [{"expression": "Apache-2.0"}]}},
       "components": items,
       "dependencies": [{"ref": "spanvyr", "dependsOn": ["macOS", "Python", "Git", "FreeCAD"]},
                        {"ref": "FreeCAD", "dependsOn": ["OCCT", "FreeCAD Python"]}]}
result = json.dumps(bom, indent=2, ensure_ascii=False) + "\n"
path = root / "SBOM.cdx.json"
if "--check" in sys.argv:
    if path.read_text() != result:
        raise ValueError("SBOM differs from dependency inventory")
else:
    path.write_text(result)
print("PASS · CycloneDX 1.6 inventory,", len(items), "external platform, runtime, build and QA entries")
