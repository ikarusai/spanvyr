"""Pace the two recorded native sessions and add a caption strip below the window."""
import json
from pathlib import Path
import subprocess
import tempfile

shots = [
    (0, "Adjustable gantry", "One 320 mm crossbeam, 21 components and four design requirements. All results are analytical."),
    (14, "Trace a shared dimension", "Six project variables drive 26 fields. Watch the rail and the two guides."),
    (21, "Inspect all 210 pairs", "Each guide overlaps the beam by 1 mm. Isolate a pair to see the 720 mm³ intersection."),
    (32, "Compare three configurations", "Only Workshop passes. Long span clears the guides but misses the footprint, travel and stress limits."),
    (46, "Edit one line in Code", "Change p_running_gap from −1 to 1.5 mm. The two guides move together."),
    (56, "Run the same requirements again", "Three of four becomes four of four. The support and prescribed loads stay the same."),
    (63, "Compare independent loads", "The model checks a 30 N point load, a factored centre lift and a 120 N/m distributed load separately."),
    (72, "Find the governing case", "The 40 N centre lift × 1.25 gives 0.501961 mm peak travel and 1.764706 MPa peak bending stress."),
    (81, "Sample five spans", "Try 300 through 340 mm at 10 mm intervals. The three shortest designs pass."),
    (89, "Apply a sample, then undo", "The 300 mm option saves 81.664 g. It is the lightest passing sample in this study."),
    (97, "Keep the revision with the result", "Return to the edited 320 mm design. The exported report records the inputs, assumptions and checks."),
    (108, "Beam fixture", "A 240 mm cantilever carries a prescribed 10 N tip load. The hanger mass sets no part of this load."),
    (120, "Inspect the failing check", "The 1 mm wall predicts 1.403423 mm of travel. The limit is 1 mm with a 0.001 mm tolerance."),
    (128, "Save the first variant", "Keep the baseline, then edit the beam section without changing the span, load or material."),
    (134, "Increase the wall to 1.5 mm", "The web and both flanges thicken. Geometry and calculated properties update together."),
    (142, "Probe the analytical solution", "Travel peaks at the free end. The bending moment is largest at the clamp. Deformation is magnified."),
    (151, "Read the result in context", "The model assumes small deflections and a rigid clamp. It excludes self-weight and fixture compliance."),
    (160, "Verify all five requirements", "Predicted travel falls to 0.984166 mm. The revised beam weighs 43.3008 g."),
    (167, "Compare the trade-off", "Adding 14.136 g leaves 0.015834 mm of nominal travel margin before the tolerance."),
    (174, "Export the drawing", "Keep the model and report together. No physical measurements or certified load ratings are implied.")
]


def run(*args):
    subprocess.run(["ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y", *args], check=True)


def duration(file):
    return float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                                         "-of", "csv=p=0", file]))


def main():
    with tempfile.TemporaryDirectory(dir="Build") as folder:
        root = Path(folder).resolve()
        labels = [["01   /   GANTRY" if start < 108 else "02   /   FIXTURE", title, line] for start, title, line in shots]
        subprocess.run(["xcrun","swift","Tools/Captions.swift",root],input=json.dumps(labels),text=True,check=True)
        lines = ["ffconcat version 1.0"]
        for index, ((start, _, _), (end, _, _)) in enumerate(zip(shots, shots[1:] + [(180, "", "")])):
            lines += [f"file title-{index}.png", f"duration {end-start}"]
        (root/"titles.ffconcat").write_text("\n".join(lines+[lines[-2]])+"\n")
        videos = ["Evidence/Walkthrough.mp4","Build/Fixture.mp4"]
        clips = [f"[{i}:v]setpts=(PTS-STARTPTS)*{seconds/duration(file):.10f},fps=24,"
                 f"tpad=stop_mode=clone:stop_duration=1,trim=end_frame={seconds*24},setpts=N/24/TB[v{i}]"
                 for i,(file,seconds) in enumerate(zip(videos,[108,72]))]
        filters = ";".join(clips+["[v0][v1]concat=n=2:v=1:a=0[view]",
                                  "[2:v]fps=24,format=yuv420p[caption]",
                                  "[view][caption]vstack=inputs=2:shortest=1[out]"])
        movie = Path("Evidence/Demo.mp4")
        run("-i",videos[0],"-i",videos[1],"-f","concat","-safe","1","-i",root/"titles.ffconcat",
            "-filter_complex",filters,"-map","[out]","-frames:v","4320","-c:v","libx264","-crf","16",
            "-threads","4","-preset","veryfast","-pix_fmt","yuv420p","-movflags","+faststart","-an",movie)
        if duration(movie) != 180:
            raise ValueError("Expected a three-minute demo")
        print("PASS · 180 seconds of captioned native gantry and beam footage")


if __name__ == "__main__":
    main()
