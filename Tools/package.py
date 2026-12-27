#!/usr/bin/env python3
"""Build and audit only a clean source commit or an extracted source inventory."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import stat
import subprocess
import tempfile
from urllib.parse import unquote
import zipfile

ROOT = Path(__file__).resolve().parents[1]
PREFIX = "IKARUS-SPANVYR-0.5.0-Source"
DEST = ROOT / "Deliverables"
SOURCE = DEST / (PREFIX + ".zip")
INVENTORY = "SourceFiles.txt"
ALLOWED = {
    "Tools": {".py", ".swift", ".sh"}, "Bridge": {".py"}, "Sources": {".swift"},
    "Docs": {".md"}, "Tests": {".py", ".swift"}, "Assets": {".plist", ".icns"},
    "Examples": {".spanvyr", ".py", ".dxf"}, "Integrations": {".py"},
    "CLI": {".swift"}, "SDK": {".py"}, "Plugins": {".py"},
    "Evidence": {".md", ".png", ".txt", ".pdf", ".mp4", ".json", ".csv", ".step", ".stl", ".obj", ".spanvyr"}
}
SPECIAL = {
    ".gitignore", ".gitattributes", "README.md", "CHANGELOG.md", "CONTRIBUTING.md", "SECURITY.md",
    "LICENSE", "NOTICE", "SBOM.cdx.json", "Tools/qa.in", "Tools/qa.txt",
    ".github/workflows/requirements.yml", ".github/dependabot.yml", ".github/ISSUE_TEMPLATE/bug.md",
    ".github/ISSUE_TEMPLATE/feature.md", ".github/pull_request_template.md"
}
REQUIRED = SPECIAL | {
    "Tools/ci.sh", "Examples/Beam fixture.spanvyr", "Examples/Adjustable gantry.spanvyr",
    "Examples/gantry.py", "Evidence/Walkthrough.mp4", "Evidence/Demo.mp4", "Evidence/Checks.txt",
    "CLI/Spanvyr.swift", "SDK/spanvyr/__init__.py", "Evidence/Gantry/configurations.json",
    "Evidence/Gantry/spans.csv", "Evidence/Gantry/tight-fit/fit.pdf", "Evidence/Gantry/workshop/review.pdf",
    "Evidence/Gantry.png", "Tests/code_edit.py", "Tests/release.py", "Evidence/CodeEdit/clear-review.pdf",
    "Evidence/CodeGap.png", "Docs/Verification.md", "Docs/Assets.md", "Tools/Icon.swift"
}


def check(condition, message):
    if not condition:
        raise ValueError(message)


def files():
    if Path(".git").exists():
        paths = subprocess.check_output(["git", "ls-tree", "-rz", "--name-only", "HEAD"]).decode().rstrip("\0").split("\0")
        subprocess.run(["git", "diff", "--exit-code", "--quiet", "HEAD", "--"], check=True)
    else:
        paths = Path(INVENTORY).read_text().splitlines()
    check(len({s.casefold() for s in paths}) == len(paths), "Duplicate source entry")
    check(REQUIRED <= set(paths), f"Missing {sorted(REQUIRED - set(paths))}")
    for name in paths:
        p = Path(name)
        check(not p.is_absolute() and p.as_posix() == name and ".." not in p.parts and
              not any(c in name for c in "\r\n\\:") and p.resolve() == ROOT / p and p.is_file(), f"Bad path {name}")
        check(name in SPECIAL or (p.suffix in ALLOWED.get(p.parts[0], set()) and
              all(not x.startswith(".") and x != "__pycache__" for x in p.parts)), f"Unlisted file {name}")
    return sorted(paths)


def review(names):
    links = 0
    tree = set(names)
    for name in names:
        p = Path(name)
        data = p.read_bytes()
        check(not re.search(rb"/Users/[a-zA-Z0-9_.-]+/|/var/folders/[a-z0-9]{2}/|/[h]ome/[^/\s]+/|BEGIN [A-Z ]*PRIVATE KEY-----", data),
              f"Local path or key marker in {name}")
        if p.suffix == ".md":
            for url in re.findall(r"\]\(([^)]+)\)", data.decode()):
                if url.startswith(("https://", "http://", "#")):
                    continue
                target = (p.parent / unquote(url.split("#")[0])).resolve().relative_to(ROOT).as_posix()
                check(target in tree or any(s.startswith(target+"/") for s in tree), f"Broken link {name} → {url}")
                links += 1
    print(f"PASS · {links} relative documentation links and path checks")


def info_for(name):
    meta = zipfile.ZipInfo(PREFIX+"/"+name, date_time=(2026, 12, 25, 0, 0, 0))
    meta.create_system = 3
    meta.external_attr = (stat.S_IFREG | (0o755 if name.endswith(".sh") else 0o644)) << 16
    return meta


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    os.chdir(ROOT)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--verify-archive", type=Path, help="Compare an archive to this exact trusted checkout before extraction")
    args = parser.parse_args()
    names = files()
    review(names)
    inventory = ("\n".join(names)+"\n").encode()
    members = names + [INVENTORY]

    def content(name):
        return inventory if name == INVENTORY else Path(name).read_bytes()

    def audit(path):
        with zipfile.ZipFile(path) as z:
            check(z.namelist() == [PREFIX+"/"+n for n in members], "Archive inventory mismatch")
            for name, item in zip(members, z.infolist()):
                meta = info_for(name)
                expected = content(name)
                check(item.external_attr == meta.external_attr and item.date_time == meta.date_time and
                      item.file_size == len(expected) and not item.extra and not item.flag_bits & 1 and
                      z.read(item) == expected, "Archive member mismatch "+name)
        print(f"PASS · {len(names)} source files plus inventory, exact bytes, paths, modes and CRCs")

    if args.verify_archive:
        audit(args.verify_archive)
        return
    check(not DEST.is_symlink(), "Unexpected output link")
    DEST.mkdir(exist_ok=True)
    if not args.check:
        with tempfile.TemporaryDirectory(dir=DEST) as tmp:
            stage = Path(tmp)
            archive = stage / SOURCE.name
            # Store without compression. Member bytes and container metadata are
            # invariant across zlib versions. Media is already compressed.
            with zipfile.ZipFile(archive, "w", zipfile.ZIP_STORED) as z:
                for name in members:
                    z.writestr(info_for(name), content(name))
            audit(archive)
            (stage / INVENTORY).write_bytes(inventory)
            (stage / "SHA256SUMS").write_text("".join(f"{digest(f)}  {f.name}\n" for f in (archive, stage/INVENTORY)))
            for f in stage.iterdir():
                f.replace(DEST/f.name)
    audit(SOURCE)
    check((DEST/INVENTORY).read_bytes() == inventory, "Inventory is stale")
    checksums = "".join(f"{digest(f)}  {f.name}\n" for f in (SOURCE, DEST/INVENTORY))
    check((DEST/"SHA256SUMS").read_text() == checksums, "Source hashes changed")
    print(checksums, end="")


if __name__ == "__main__":
    main()
