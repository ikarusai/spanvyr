#!/usr/bin/env python3
"""Regression guard for the shipped code and externally referenced system symbols.

This matches imports and known APIs in the app and bridge. Runtime IP-denial and
negative-control tests are independent of this guard. No packages are downloaded.
"""
from pathlib import Path
import ast
import os
import plistlib
import re
import subprocess

root = Path(__file__).resolve().parents[1]
os.chdir(root)
if not __debug__:
    raise SystemExit("Assertions must be enabled.")
files = sorted(Path("Sources").rglob("*.swift"))
bridge = Path("Bridge/Kernel.py").read_text(encoding="utf8")
source = "\n".join(f.read_text(encoding="utf8") for f in files)
imports = set(re.findall(r"(?m)^\s*(?:@\w+\s+)?import\s+(\w+)",source))
allowed = {"CryptoKit","AppKit","CoreGraphics","CoreText","Darwin","Foundation","Metal","Observation",
           "PDFKit","SwiftUI","UniformTypeIdentifiers","simd"}
assert imports <= allowed, imports - allowed
tree = ast.parse(bridge)
modules = set()
for node in ast.walk(tree):
    if isinstance(node,ast.Import): modules.update(item.name for item in node.names)
    if isinstance(node,ast.ImportFrom): modules.add(node.module)
assert modules <= {"json","math","os","sys","traceback","FreeCAD","Part"}, modules
forbidden = re.compile(r"(?i)\b(?:URLSession|URLRequest|NSURLConnection|CFNetwork|NWConnection|NWPathMonitor|"
                       r"WKWebView|MKMapView|socket|connect|sendto|getaddrinfo|requests|urllib|httpx|eval|exec|"
                       r"__import__|dlopen|dlsym)\s*(?:\.|\()|(?:https?|wss?|ftp)://")
assert not forbidden.findall(source+"\n"+bridge), forbidden.findall(source + "\n" + bridge)
assert len(re.findall(r"\bProcess\s*\(",source)) == 2
assert 'process.executableURL = URL(fileURLWithPath:"/usr/bin/git")' in source
assert 'process.executableURL = interpreter' in source
assert 'process.arguments = ["-I","-B",script.path]' in source
assert '"/Applications/FreeCAD.app/Contents/Resources/bin/python"' in source
assert 'Bundle.main.url(forResource:"Kernel",withExtension:"py")' in source
assert all("/Users/" not in t for t in (source,bridge))
assert "fatalError(" not in source and "try!" not in source
manifest = plistlib.loads(Path("Assets/Info.plist").read_bytes())
assert manifest["CFBundleShortVersionString"]=="0.5.0"
assert manifest["CFBundleIdentifier"]=="ai.ikarus.spanvyr"
assert "NSAppTransportSecurity" not in manifest
print("PASS · source audit ·",len(files),"Swift files, approved import sets, fixed local Git and kernel processes, no matched network calls")

# Validate literal symbols used by the UI and by model enums on the running system.
icons = set()
for block in re.findall(r'var icon:\s*String\s*\{(.*?)\n    \}',source,re.S):
    icons.update(re.findall(r'"([A-Za-z0-9.]+)"',block))
for line in source.splitlines():
    for match in re.finditer(r'(?:systemImage|systemName|icon)\s*:\s*',line):
        expression = line[match.end():].split(")")[0].split(",")[0]
        if "?" in expression: expression = expression.split("?",1)[1]
        icons.update(re.findall(r'"([A-Za-z0-9.]+)"',expression))
    for match in re.finditer(r'\b(?:Tool|StudioAction)\(([^,]+),([^,\)]+)',line):
        icons.update(re.findall(r'"([A-Za-z0-9.]+)"',match.group(2)))
assert len(icons)>55
swift_test = r'''
import AppKit
var names = [String]()
while let name = readLine() { names.append(name) }
guard names.count > 55 else { exit(2) }
let missing = names.filter { NSImage(systemSymbolName:$0,accessibilityDescription:nil)==nil }
if !missing.isEmpty {
    print("Missing system symbols",missing)
    exit(1)
}
print("PASS ·",names.count,"system symbols resolve locally on this macOS")
'''
subprocess.run(["xcrun","swift","-e",swift_test],input="\n".join(sorted(icons)),text=True,check=True)
