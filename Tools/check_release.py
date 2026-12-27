#!/usr/bin/env python3
"""Audit the packaged Mac build and optionally start the extracted, uninstrumented binary."""
from pathlib import Path
import argparse
import os
import platform
import plistlib
import subprocess
import tempfile
import zipfile
import build

if not __debug__:
    raise SystemExit("Assertions must be enabled.")
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--launch",action="store_true",help="Probe a new background session using Launch Services")
args = parser.parse_args()
os.chdir(build.ROOT)
base = Path("Build/Private")
archive = base / ("IKARUS-SPANVYR-0.5.0-Mac-"+platform.machine()+".zip")
expected = {Path(build.PACKET)/"Examples"/(label+".spanvyr") for label in build.SAMPLES}
expected.update(Path(build.PACKET)/name for name in ("Start Here.md","Dependencies.md"))
bundle = Path(build.PACKET)/build.NAME/"Contents"
expected.update(bundle/name for name in ("Info.plist","MacOS/Studio","Resources/Studio.icns","Resources/Kernel.py","_CodeSignature/CodeResources"))

with zipfile.ZipFile(archive) as z:
    seen = [Path(x.filename) for x in z.infolist() if not x.is_dir()]
    assert z.testzip() is None and len(seen)==len(set(seen)) and set(seen)==expected, set(seen)^expected
    for info in z.infolist():
        path = Path(info.filename)
        assert not path.is_absolute() and ".." not in path.parts and path.parts[0]==build.PACKET
        assert (info.external_attr >> 16) & 0o170000 != 0o120000
    print("PASS · Mac package file list, CRC and paths ·",len(seen),"files")

with tempfile.TemporaryDirectory(prefix="StudioRelease-") as directory:
    root = Path(directory)
    build.run(["ditto","-x","-k",archive,root])
    packet = root / build.PACKET
    app = packet / build.NAME
    for item in expected:
        if bundle in item.parents:
            original = Path(build.NAME)/"Contents"/item.relative_to(bundle)
        elif "Examples" in item.parts:
            original = Path("Examples")/item.name
        else:
            original = Path("Docs")/item.name.replace("Start Here","StartHere")
        assert (root/item).read_bytes()==original.read_bytes(),item
    for name,original in [("Studio.icns","Assets/Studio.icns"),("Kernel.py","Bridge/Kernel.py")]:
        assert (app/"Contents/Resources"/name).read_bytes()==Path(original).read_bytes(),name
    # The distributed archive must always pass strict verification as extracted.
    build.run(["codesign","--verify","--strict",app])
    print("PASS · extracted app passes strict signature verification")
    local = Path(build.NAME)
    assert not local.is_symlink() and not any(p.is_symlink() for p in local.rglob("*"))
    localfiles = {p.relative_to(local) for p in local.rglob("*") if p.is_file()}
    assert localfiles == {p.relative_to(app) for p in app.rglob("*") if p.is_file()}
    build.run(["codesign","--verify",local])
    strict = subprocess.run(["codesign","--verify","--strict","--verbose=4",local],capture_output=True,text=True)
    if strict.returncode:
        # Desktop locations can reattach the Finder bundle flag immediately
        # after a build. Do not edit the user's metadata or waive any other error.
        message = "Disallowed xattr com.apple.FinderInfo found on "+str(local.resolve())
        if message not in strict.stdout + strict.stderr:
            raise SystemExit(strict.stdout + strict.stderr)
        flag = bytes.fromhex(subprocess.check_output(["xattr","-px","com.apple.FinderInfo",local],text=True))
        assert flag == bytes(8)+bytes([32])+bytes(23), "Unexpected Finder metadata"
        duplicate = root / "WorkingCopy.app"
        build.run(["ditto",local,duplicate])
        if "com.apple.FinderInfo" in subprocess.check_output(["xattr",duplicate],text=True).splitlines():
            build.run(["xattr","-d","com.apple.FinderInfo",duplicate])
        build.run(["codesign","--verify","--strict",duplicate])
        print("NOTE · local app passes standard verification. Strict in-place verification objects to FinderInfo on its root.")
        print("PASS · temporary copy passes strict verification without the Finder flag")
    else:
        print("PASS · local app passes strict signature verification in place")
    info = plistlib.loads((app/"Contents/Info.plist").read_bytes())
    assert info["CFBundleIdentifier"]==build.BUNDLE and info["CFBundleShortVersionString"]=="0.5.0"
    assert "LSUIElement" not in info and info["LSMinimumSystemVersion"]=="14.0"
    exe = app/"Contents/MacOS/Studio"
    assert os.access(exe,os.X_OK)
    assert subprocess.check_output(["lipo","-archs",exe],text=True).strip()==platform.machine()
    libs = subprocess.check_output(["otool","-L",exe],text=True).splitlines()[1:]
    assert libs and all(row.strip().startswith(("/System/Library/","/usr/lib/")) for row in libs)
    assert not any(s in exe.read_bytes() for s in [b"STUDIO_SUITE",b"STUDIO_OUTPUT",b"Access-TinyLoad", b"/Users/"])
    print("PASS · local bundle contents match extracted release,",platform.machine(),len(libs),"system link entries, no check harness",flush=True)
    if args.launch:
        build.run(["xcrun","swiftc","-parse-as-library","-swift-version","6","-warnings-as-errors","-target",
                   platform.machine()+"-apple-macosx14.0","Tools/LaunchProbe.swift","-o",root/"LaunchProbe"])
        build.run([root/"LaunchProbe",app],timeout=30)
