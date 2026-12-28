"""Render every MLT filter Kdenlive can reach: none may take the program down. Needs no window."""
import re
import subprocess
from concurrent.futures import ThreadPoolExecutor

import pytest

CHUNKS = 6
# These crash MLT however they are given frames, but Kdenlive does not offer them to anyone: the sox ones abort inside
# libsox, and avfilter.blackdetect_vulkan is in Kdenlive's excluded_effects.txt. Nothing else may be added without
# checking the same.
NOT_OFFERED = {"sox.hilbert", "sox.loudness", "sox.vad", "avfilter.blackdetect_vulkan"}


def melt(cwd, *args):
    # some filters write files into the current directory
    return subprocess.run(["melt", *args], cwd=cwd, capture_output=True, text=True, errors="replace", timeout=120)


def crashes(clip, name, image_format, then):
    args = [str(clip), "out=3", "-attach", name, *then, "-consumer", "null", "real_time=-1",
            "terminate_on_pause=1", f"mlt_image_format={image_format}"]
    try:
        code = melt(clip.parent, *args).returncode
    except subprocess.TimeoutExpired:
        return None  # slow is not what we are looking for
    if code < 0 or code >= 128:
        return f"{name} {' '.join(then)} [{image_format}] exit {code}"
    return None


@pytest.mark.parametrize("chunk", range(CHUNKS))
def test_no_filter_crashes(tmp_path, chunk):
    clip = tmp_path / "clip.mp4"
    subprocess.run(["ffmpeg", "-v", "error", "-f", "lavfi", "-i", "testsrc=duration=1:size=640x360:rate=25", "-f", "lavfi",
                    "-i", "sine=duration=1", "-shortest", str(clip)], check=True, timeout=60)
    names = re.findall(r"^  - (\S+)$", melt(tmp_path, "-query", "filters").stdout, re.MULTILINE)
    assert len(names) > 300, names
    cases = [(clip, name, image_format, then) for name in names[chunk::CHUNKS] if name not in NOT_OFFERED for image_format in ("rgba", "yuv422")
             for then in ([], ["-attach", "boxblur"])]
    with ThreadPoolExecutor(4) as pool:
        found = []
        for crash in pool.map(lambda case: crashes(*case), cases):
            if crash:
                print("CRASH", crash, flush=True)
                found.append(crash)
    print(f"{len(names[chunk::CHUNKS])} filters, {len(cases)} renders, {len(found)} crashes")
    assert not found, "\n".join(found)
