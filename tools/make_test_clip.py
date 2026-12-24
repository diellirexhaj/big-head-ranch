"""Big Head Ranch (cinema seat): renders the small built-in test film from the game's OWN screenshots.

Usage:  python tools/make_test_clip.py OUT.ogv PIC1.png PIC2.png PIC3.png PIC4.png
Needs the python package imageio-ffmpeg (it carries its own ffmpeg.exe). The result is a 10 second
Ogg Theora film, 640x360, slow zoom over each picture with soft fades and a quiet held chord as sound.
No outside footage, no generated art: only pictures the game itself rendered.
"""
import subprocess
import sys

import imageio_ffmpeg


def main() -> int:
    if len(sys.argv) < 3:
        print(__doc__)
        return 1
    out = sys.argv[1]
    pics = sys.argv[2:]
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    each = 10.0 / len(pics)
    fps = 24
    frames = int(each * fps)
    args = [ff, "-y", "-hide_banner", "-loglevel", "error"]
    for p in pics:
        args += ["-i", p]   # one still picture; zoompan below turns it into `frames` frames
    args += ["-f", "lavfi", "-t", "10", "-i",
             "sine=frequency=220:sample_rate=44100,volume=0.12"]
    args += ["-f", "lavfi", "-t", "10", "-i",
             "sine=frequency=277.18:sample_rate=44100,volume=0.09"]
    args += ["-f", "lavfi", "-t", "10", "-i",
             "sine=frequency=329.63:sample_rate=44100,volume=0.08"]
    parts = []
    for i in range(len(pics)):
        # slow push-in, alternating left/right drift; short fade at both ends of every picture
        drift = "iw/2-(iw/zoom/2)" if i % 2 == 0 else "iw/2-(iw/zoom/2)+on*0.4"
        parts.append(
            "[%d:v]scale=1280:720:force_original_aspect_ratio=increase,crop=1280:720,"
            "zoompan=z='1+on*0.0012':x='%s':y='ih/2-(ih/zoom/2)':d=%d:s=640x360:fps=%d,"
            "fade=t=in:st=0:d=0.35,fade=t=out:st=%.2f:d=0.35,setsar=1[v%d]"
            % (i, drift, frames, fps, each - 0.35, i))
    vin = "".join("[v%d]" % i for i in range(len(pics)))
    n = len(pics)
    parts.append("%sconcat=n=%d:v=1:a=0[vout]" % (vin, n))
    parts.append("[%d:a][%d:a][%d:a]amix=inputs=3:normalize=0,afade=t=in:st=0:d=1.5,afade=t=out:st=8:d=2[aout]"
                 % (n, n + 1, n + 2))
    args += ["-filter_complex", ";".join(parts), "-map", "[vout]", "-map", "[aout]",
             "-c:v", "libtheora", "-pix_fmt", "yuv420p", "-q:v", "5", "-c:a", "libvorbis", "-q:a", "2", "-ac", "2",
             "-t", "10", out]
    r = subprocess.run(args)
    return r.returncode


if __name__ == "__main__":
    sys.exit(main())
