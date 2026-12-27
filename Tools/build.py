#!/usr/bin/env python3
"""Native single-window SwiftUI app, built with macOS Command Line Tools only."""
from pathlib import Path
import argparse, os, plistlib, shutil, subprocess, sys, tempfile, platform

ROOT = Path(__file__).resolve().parents[1]
os.chdir(ROOT)
BUILD = ROOT / "Build"
BUILD.mkdir(exist_ok=True)
ARCH = platform.machine()
if platform.system() != "Darwin" or ARCH not in ("arm64", "x86_64"):
    raise SystemExit("Run on macOS with Command Line Tools and Swift 6.")
NAME = "IKARUS SPANVYR.app"
BUNDLE = "ai.ikarus.spanvyr"
PACKET = "IKARUS SPANVYR 0.5.0"
SAMPLES = ("Adjustable gantry","Beam fixture","Flexure rig", "EPQ coupon", "Warren bridge", "Angle bracket",
           "Bearing plate - requires FreeCAD", "Design review - simulated trials")

def run(args, **kwargs):
    return subprocess.run([str(a) for a in args], check=True, **kwargs)

def build(stage, args):
    check = args.check
    app = stage / ("StudioCheck.app" if check else NAME)
    contents = app / "Contents"
    executable = contents / "MacOS" / "Studio"
    contents.mkdir(parents=True)
    executable.parent.mkdir()
    resources = contents / "Resources"
    resources.mkdir()
    info = plistlib.loads(Path("Assets/Info.plist").read_bytes())
    if check:
        info["CFBundleIdentifier"] = BUNDLE + ".checks"
        info.pop("CFBundleDocumentTypes")
        info.pop("UTExportedTypeDeclarations")
        info.pop("UTImportedTypeDeclarations")
        info["LSUIElement"] = True
    (contents/"Info.plist").write_bytes(plistlib.dumps(info))
    for resource in [Path("Assets/Studio.icns"), Path("Bridge/Kernel.py")]:
        (resources / resource.name).write_bytes(resource.read_bytes())
    files = sorted(Path("Sources").glob("**/*.swift"))
    options = ["-j","4","-swift-version","6","-warnings-as-errors","-target",ARCH + "-apple-macosx14.0"]
    if args.release or args.optimized:
        options += ["-O","-whole-module-optimization"]
    if check:
        options += ["-D","STUDIO_CHECKS"]
        files += sorted(Path("Tools").glob("Entry*.swift"))
    run(["xcrun","swiftc",*options,*files,"-o",executable])
    run(["plutil","-lint",contents/"Info.plist"])
    run(["xattr","-cr",app])
    run(["codesign","--force","--sign","-","--timestamp=none",app])
    run(["codesign","--verify","--strict",app])
    if check:
        for suite in dict.fromkeys(args.suites or ["flow"]):
            if suite not in ("demo","fixture-demo","workbench","ide","flow","access","layouts","capture","documents","standalone","restore","modeling"):
                raise SystemExit("Unknown check suite " + suite)
            binary = executable
            if suite=="standalone":
                copy = stage / "StudioWithoutBridge.app"
                shutil.copytree(app,copy,ignore=shutil.ignore_patterns("Kernel.py","_CodeSignature"))
                run(["codesign","--force","--sign","-","--timestamp=none",copy])
                run(["codesign","--verify","--strict",copy])
                binary = copy / "Contents/MacOS/Studio"
            print("Running",suite,flush=True)
            run([sys.executable,"Tools/check_entry.py",binary,suite])
        return
    if args.release:
        dest = BUILD / "Private"
        dest.mkdir(exist_ok=True)
        archive = stage / "Native.zip"
        packet = stage / PACKET
        packet.mkdir()
        run([sys.executable,"Tests/review_example.py"])
        shutil.copytree(app,packet / NAME,copy_function=shutil.copy)
        (packet/"Examples").mkdir()
        for sample in SAMPLES:
            filename = sample + ".spanvyr"
            shutil.copyfile(ROOT/"Examples"/filename,packet/"Examples"/filename)
        for source,target in [("StartHere.md","Start Here.md"),("Dependencies.md","Dependencies.md")]:
            shutil.copyfile(ROOT/"Docs"/source,packet/target)
        run(["ditto","-c","-k","--keepParent","--norsrc","--noextattr",packet,archive])
        run(["ditto","-x","-k",archive,stage/"Checked"])
        unpacked = stage / "Checked" / PACKET / NAME
        run(["codesign","--verify","--strict",unpacked])
        if (unpacked/"Contents/MacOS/Studio").read_bytes() != executable.read_bytes():
            raise SystemExit("Bundle verification failed")
        shutil.copyfile(archive,dest/("IKARUS-SPANVYR-0.5.0-Mac-"+ARCH+".zip"))
    target = ROOT / NAME
    if target.exists():
        if target.is_symlink() or plistlib.loads((target/"Contents/Info.plist").read_bytes())["CFBundleIdentifier"] != BUNDLE:
            raise SystemExit("Unexpected existing bundle. Refusing to replace it.")
        target.rename(stage/"Prior.app")
    try:
        app.rename(target)
        run(["codesign","--verify",target])
    except Exception:
        if target.exists() and not app.exists():
            target.rename(stage/"Failed.app")
        if (stage/"Prior.app").exists() and not target.exists():
            (stage/"Prior.app").rename(target)
        raise
    print("Built", target)

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--release", action="store_true")
    group.add_argument("--check", action="store_true")
    parser.add_argument("--optimized",action="store_true",help="Use the same compiler optimizations as the release in local checks")
    parser.add_argument("suites",nargs="*")
    with tempfile.TemporaryDirectory(prefix="SpanvyrStudio-") as directory:
        build(Path(directory),parser.parse_args())
