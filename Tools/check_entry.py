#!/usr/bin/env python3
"""Run the real SwiftUI entry point with local event instrumentation and IP denied."""
from pathlib import Path
import os, socket, subprocess, sys, tempfile, shutil

policy = '(version 1)(allow default)(deny network-outbound (remote ip "*:*"))(deny network-inbound (local ip "*:*"))'
sandbox = ["/usr/bin/sandbox-exec", "-p", policy]
# Prove the local-only network control before exercising the app. System networking is untouched.
with socket.socket() as listener:
    listener.bind(("127.0.0.1",0))
    listener.listen(2)
    with socket.create_connection(listener.getsockname(),timeout=1):
        listener.accept()[0].close()
    check = """
import errno, socket, sys
with socket.socket() as client:
    client.settimeout(1)
    result = client.connect_ex(("127.0.0.1",int(sys.argv[1])))
    if result not in (errno.EACCES,errno.EPERM): raise SystemExit("IP policy failed: "+str(result))
print("PASS · local socket reachable in control and denied in sandbox",flush=True)
"""
    subprocess.run(sandbox+[sys.executable,"-c",check,str(listener.getsockname()[1])],check=True,timeout=8)
dest = Path(os.environ.get("STUDIO_SNAPSHOTS","Build/Snapshots"))
if sys.argv[2:] == ["fixture-demo"]:
    dest = dest / "FixtureMovie"
dest.mkdir(parents=True,exist_ok=True)
with tempfile.TemporaryDirectory(prefix="StudioEntry-") as stage:
    env = {**os.environ,"STUDIO_OUTPUT":stage,"STUDIO_SUITE":",".join(sys.argv[2:])}
    if env["STUDIO_SUITE"] == "standalone":
        shutil.copytree("Examples", Path(stage)/"Samples")
    elif env["STUDIO_SUITE"] == "restore":
        shutil.copyfile("Examples/Design review - simulated trials.spanvyr", Path(stage)/"Draft.spanvyr")
    result = subprocess.run(sandbox+[sys.argv[1]],env=env,timeout=185,stdout=subprocess.PIPE,text=True)
    print(result.stdout,flush=True)
    for f in Path(stage).iterdir():
        if f.is_file() and f.suffix in [".jpg",".png",".txt",".csv",".pdf",".json"]:
            shutil.copyfile(f,dest/f.name)
    result.check_returncode()
    if "PASS · native entry" not in result.stdout:
        raise SystemExit("No entry success marker")
