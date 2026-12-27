"""Encode live native window frames with local FFmpeg. No audio track."""
from pathlib import Path
import json
import os
import subprocess

os.chdir(Path(__file__).resolve().parents[1])
frames = Path(os.environ.get("STUDIO_SNAPSHOTS","Build/Snapshots"))
times = json.loads((frames/"demo-times.json").read_text())
assert len(times)>80 and all(x<y for x,y in zip(times,times[1:]))
manifest = frames/"frames.ffconcat"
lines = ["ffconcat version 1.0"]
for index,t in enumerate(times):
    lines += [f"file demo-{index:04d}.jpg",f"duration {times[index+1]-t if index+1<len(times) else 0.3:.6f}"]
manifest.write_text("\n".join(lines)+"\n")
out = Path(os.environ.get("STUDIO_MOVIE","Evidence/Walkthrough.mp4"))
out.parent.mkdir(exist_ok=True)
subprocess.run(["ffmpeg","-hide_banner","-loglevel","error","-y","-f","concat","-safe","1","-i",manifest,
                "-vf","fps=24,scale=1440:900:flags=lanczos,format=yuv420p","-c:v","libx264","-crf","16",
                "-threads","4","-movflags","+faststart","-an",out],check=True)
streams = json.loads(subprocess.check_output(["ffprobe","-v","error","-show_streams","-of","json",out]))["streams"]
assert len(streams)==1 and streams[0]["codec_type"]=="video" and abs(float(streams[0]["duration"])-times[-1])<1
print(f"PASS · {len(times)} native captures, {times[-1]:.2f} seconds, H.264, no audio")
