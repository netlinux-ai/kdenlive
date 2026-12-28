"""Problems other people have reported, reproduced. Each test names its report: https://bugs.kde.org/<number>"""
import gettext
import re
import subprocess
import time

import kdl
from kdl import wait_for


def test_530967_cut_clip_with_fade_out(app, tmp_path):
    """Cutting a selected clip that ends in a fade crashed 26.12.0 (also 530902 and 530523).

    The crash needs the effect panel to be showing the clip, so the clip must be a single item, not a
    picture and sound pair selected together."""
    app.add_color_clip()
    app.insert_in_timeline()
    app.focus_timeline()
    app.key("ctrl+a")
    app.add_effect("Fade out")
    app.seek(2)
    app.key("ctrl+a")
    time.sleep(1)  # let the effect panel load
    app.key("shift+r")
    time.sleep(1)
    app.check_alive()
    project = app.save_as(tmp_path / "cut.kdenlive")
    assert len(project.timeline_clips()) == 2
    assert project.effects() == ["fade_to_black"], "only the second half keeps the fade"


def test_522551_duplicate_sequence_keeps_effects_single(app, tmp_path):
    """Duplicating a sequence gave the copy every master effect twice."""
    app.open_bin_folder("Sequences")
    app.window.find("Sequence 1", "table cell").click()
    app.add_effect("Sepia")
    assert app.save_as(tmp_path / "before.kdenlive").all_effects().count("sepia") == 1
    app.tab("Project Bin")
    app.window.find("Sequence 1", "table cell").click()
    app.menu("Media", "Duplicate Clip")
    project = app.save_as(tmp_path / "after.kdenlive")
    assert project.all_effects().count("sepia") == 2, "one in the original and one in the copy"


def test_508165_delete_subtitle_layer_in_spanish(launch):
    """Manage Subtitles always deleted layer 0 in languages that write "Capa S1" without a space before the number."""
    # Any installed locale other than C lets LANGUAGE choose the translation
    app = launch(env={"LC_ALL": "de_DE.UTF-8", "LANGUAGE": "es"})
    _ = gettext.translation("kdenlive", kdl.PREFIX / "share/locale", ["es"]).gettext
    app.focus_timeline()
    app.key("shift+s")  # a subtitle, on layer 0
    app.menu(_("Sequence"), _("Subtitles"), _("Manage Subtitles"))
    dialog = app.dialog(re.compile("subtítulos", re.I))
    dialog.find(_("Layers and Content"), "page tab").click()
    dialog.find(_("New Layer"), "button").click()
    layer = _("Layer ")
    assert not layer.endswith(" "), "the translation changed: pick another language"

    def subtitles():
        return [c.name for c in dialog.find_all(role="table cell", hidden=True) if c.name == _("Add Text")]

    dialog.find(layer + "0", "table cell").click()
    app.key("Right")  # unfold layer 0
    wait_for(subtitles, 5, "the subtitle in the list")
    dialog.find(layer + "1", "table cell").click()
    next(b for b in dialog.find_all(role="button") if b.id.endswith("buttonDeleteLayer")).click()
    time.sleep(1)
    # The bug deleted layer 0 instead, subtitle included and without asking, as layer 1 is empty
    assert len(app.windows()) == 2, f"unexpected question: {app.windows()}"
    assert not dialog.find_all(layer + "1", "table cell"), "layer 1 is still there"
    dialog.find(layer + "0", "table cell").click()
    app.key("Right")
    wait_for(subtitles, 5, "the subtitle to still be there")


def test_512264_wave_moves_transparency(tmp_path):
    """The Wave effect moved the picture but not its transparency, leaving black where the picture had been."""
    shape, frame = tmp_path / "shape.png", tmp_path / "frame.png"
    subprocess.run(["convert", "-size", "640x360", "xc:none", "-fill", "red", "-draw", "rectangle 200,100 440,260",
                    str(shape)], check=True)
    subprocess.run(["melt", "color:blue", "out=0", "-track", str(shape), "out=0", "-attach", "wave", "start=30",
                    "-transition", "qtblend", "a_track=0", "b_track=1", "-consumer", f"avformat:{frame}",
                    "vcodec=png", "f=image2", "width=640", "height=360"], check=True, timeout=60)
    pixels = subprocess.run(["convert", str(frame), "-depth", "8", "rgb:-"], check=True, capture_output=True).stdout
    black = sum(max(pixels[i:i + 3]) < 30 for i in range(0, len(pixels), 3))
    assert len(pixels) == 640 * 360 * 3
    assert black < 300, f"{black} black pixels between a red shape and a blue background"


def test_waveform_before_box_blur():
    """FFmpeg 8.0.1 segfaults if its waveform filter is given RGBA; MLT did so when an RGB filter followed."""
    subprocess.run(["melt", "color:red", "out=3", "-attach", "avfilter.waveform", "-attach", "boxblur", "-consumer",
                    "null", "real_time=-1", "terminate_on_pause=1"], check=True, timeout=60)
