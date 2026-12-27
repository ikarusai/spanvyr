#!/usr/bin/env python3
"""Collect local evidence from a successful optimized run without copying the private run directory."""
from pathlib import Path
import argparse
import hashlib
import os
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
SCREENSHOTS = (
    "Configurations", "SpanStudy", "SharedCode", "SharedDiagnostic", "CodeGap", "CodeClear", "CodeShort",
    "Gantry", "Parameters", "Clashes", "GuideSection", "Isolated", "Workshop", "Clearance", "GantryChecks", "Envelope", "Uplift", "EnvelopeDark", "Filters", "LongSpan",
    "Points", "Fixture", "Fail", "Regenerated", "Pass", "Variants", "Solved", "Manufacture", "Night", "Revision", "Proposal", "Evidence", "Search", "Diagnostics",
    "Design", "Assembly", "Sketch", "Bearing", "Simulation", "Shear", "Bridge",
    "Elements", "Convergence", "Optimize", "Compare", "Sensitivity", "Challenge", "Experiment",
    "Drawing", "Report", "Large-Equations", "Large-Experiment", "Compact-Simulation",
    "Light-Design", "Portrait-Assembly", "Loads-Back", "Loads-Top", "Loads-Bottom"
)
PDFS = {"Report-Review.pdf":"Design-review.pdf", "Drawing-rig.pdf":"Flexure-rig.pdf"}

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def collect(verify, release):
    checked, audited = verify.read_text(), release.read_text()
    for item in ("Swift tests with release optimizations", "checks · 0 failed",
                 "PASS · Native ↔ OCCT", "PASS · exact virtual work", "PASS · Warren ·",
                 "PASS · native entry through StudioApp", "PASS · all requested suites completed",
                 "PASS · 180 N/m demo, displayed FE errors", "PASS · Open refused the reserved recovery path",
                 "PASS · native shared edit, stale proposal rejection, undo, redo and annotated save/reopen",
                 "PASS · app, CLI and SDK matched all three model revisions, assignments, units, checks, JSON and Markdown"):
        assert item in checked, item
    assert checked.count("PASS · local socket reachable in control and denied in sandbox") == 8
    assert all("PASS · native entry, " + s in checked for s in
               ("workbench","modeling","accessibility","layouts","no optional bridge","recovery"))
    for item in ("PASS · extracted app passes strict signature verification",
                 "PASS · local bundle contents match extracted release",
                 "PASS · Launch Services opened the non-instrumented"):
        assert item in audited, item
    assert not re.search(r"(?m)^FAIL|^Traceback ",checked+audited)
    dest = Path("Evidence")
    dest.mkdir(exist_ok=True)
    camera = []
    for name in SCREENSHOTS:
        path = Path("Build/Snapshots")/(name + ".png")
        original = path.read_bytes()
        assert original.startswith(b"\x89PNG\r\n\x1a\n")
        rows = re.findall(r"(?m)^Capture " + re.escape(name) + r" · (\d+) × (\d+) pt · (\d+) bytes$", checked)
        assert rows and str(len(original)) == rows[-1][2], name
        w, h = map(int, rows[-1][:2])
        # Preserve aspect ratio and cap the long edge at 1440 px.
        pixels = int.from_bytes(original[16:20],"big"),int.from_bytes(original[20:24],"big")
        assert abs(pixels[0]/pixels[1]-w/h) < 0.01
        reduced = dest/path.name
        if max(pixels)>1440:
            subprocess.run(["/usr/bin/sips","-Z","1440",path,"--out",reduced],check=True,stdout=subprocess.DEVNULL)
        else:
            shutil.copyfile(path,reduced)
        camera.append(f"{name} · {w} × {h} pt · original SHA-256 {digest(path)}")
    for name, target in PDFS.items():
        base = Path("Build")/name
        assert base.read_bytes().startswith(b"%PDF-")
        shutil.copyfile(base,dest/target)
    # Include only known generated lines. Never copy AX trees, home paths, temporary directories or manual test files.
    prefixes = ("IKARUS SPANVYR ", "ProductName:", "ProductVersion:", "BuildVersion:", "arm64","x86_64",
                "swift-driver version:", "Target:", "Python ", "Swift tests ", "Swift Studio ", "PASS ",
                "UDL ·", "Projection ·", "Metal ·", "Timing ·", "Centre uy ", "Running ", "NOTE ·")
    document = ["Selected lines from Tools/verify.sh --kernel --optimized", ""]
    for line in checked.splitlines():
        if line.startswith(prefixes):
            document.append(line)
        elif re.fullmatch(r"\d+\.\d+(?:\.\d+)?",line):
            document.append("macOS SDK "+line)
    document += ["","Selected lines from the release and launch audit",""]
    document += [line for line in audited.splitlines() if line.startswith(("PASS ·","NOTE ·","Running local working copy"))]
    document += ["","Window captures before downsampling",""]+camera
    text = "\n".join(document)+"\n"
    assert "/Users/" not in text and "/var/folders/" not in text
    (dest/"Checks.txt").write_text(text,encoding="utf8")
    print("PASS · evidence from validated logs ·",len(SCREENSHOTS),"captures,",len(PDFS),"PDFs")

if __name__=="__main__":
    if not __debug__:
        raise SystemExit("Run with assertions enabled.")
    os.chdir(ROOT)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("verify",type=Path)
    parser.add_argument("release",type=Path)
    args = parser.parse_args()
    collect(args.verify,args.release)
