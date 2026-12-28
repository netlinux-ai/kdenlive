"""Editing: what the user does on screen is checked against the saved project file."""
import re
import subprocess
import time

from kdl import wait_for


def test_insert_and_select_clips(app):
    """What KDE's insertclip.py checks, reading the status label Kdenlive now uses."""
    app.add_color_clip()
    app.insert_in_timeline()
    app.insert_in_timeline()
    app.focus_timeline()
    app.key("ctrl+a")
    app.wait_status("2 items selected (00:10:00)")


def test_import_media(app, media, tmp_path):
    app.import_file(media)
    app.insert_in_timeline()
    project = app.save_as(tmp_path / "import.kdenlive")
    assert len(project.timeline_clips()) == 2, "expected one video and one audio clip"


def test_undo_and_redo(app, tmp_path):
    app.add_color_clip()
    app.insert_in_timeline()
    app.insert_in_timeline()
    app.key("ctrl+z")
    assert len(app.save_as(tmp_path / "undone.kdenlive").timeline_clips()) == 1
    app.key("ctrl+shift+z")
    assert len(app.save_as(tmp_path / "redone.kdenlive").timeline_clips()) == 2


def test_cut_clip(app, media, tmp_path):
    app.import_file(media)
    app.insert_in_timeline()
    app.seek(2)
    app.key("shift+r")
    clips = app.save_as(tmp_path / "cut.kdenlive").timeline_clips()
    halves = [("00:00:00.000", "00:00:01.960"), ("00:00:02.000", "00:00:03.960")]
    assert sorted((c.get("in"), c.get("out")) for c in clips) == sorted(halves * 2), "video and audio cut at 2 s"


def test_delete_clip(app, tmp_path):
    app.add_color_clip()
    app.insert_in_timeline()
    app.focus_timeline()
    app.key("ctrl+a", "Delete")
    assert app.save_as(tmp_path / "deleted.kdenlive").timeline_clips() == []


def test_add_effect(app, tmp_path):
    app.add_color_clip()
    app.insert_in_timeline()
    app.focus_timeline()
    app.key("ctrl+a")
    app.tab("Effects")
    search = wait_for(lambda: [c for c in app.window.find_all(role="text") if "ffect" in c.id], 10, "effect search")[0]
    search.click()
    app.type("sepia")
    app.window.find(re.compile("^Sepia"), "table cell").click(double=True)
    time.sleep(1)
    assert "sepia" in app.save_as(tmp_path / "effect.kdenlive").effects()


def test_reopen_saved_project(launch, tmp_path):
    path = tmp_path / "round trip.kdenlive"
    first = launch()
    first.add_color_clip()
    first.insert_in_timeline()
    before = len(first.save_as(path).timeline_clips())
    first.quit()

    second = launch(path)
    second.wait_title("round trip")
    assert "Color Clip" in second.bin_items()
    assert len(second.save_as(tmp_path / "again.kdenlive").timeline_clips()) == before == 1


def test_playback_moves_playhead(app):
    app.add_color_clip()
    app.insert_in_timeline()
    app.seek(0)
    app.key("space")
    wait_for(lambda: app.position() > "00:00:00:10", 10, "the playhead to move during playback")
    app.key("space")
    time.sleep(1)
    stopped = app.position()
    time.sleep(1)
    assert app.position() == stopped, "playback did not stop"


def test_render(app, media, tmp_path):
    output = tmp_path / "out.mp4"
    app.import_file(media)
    app.insert_in_timeline()
    app.save_as(tmp_path / "render.kdenlive")
    app.key("ctrl+Return")
    dialog = app.dialog("Rendering")
    dialog.find(id="out_file.KLineEdit").click()
    app.key("ctrl+a")
    app.type(str(output))
    dialog.find("Render to File", "button").click()

    def probe():
        r = subprocess.run(["ffprobe", "-v", "error", "-count_frames", "-show_entries",
                            "stream=codec_type,width,height,nb_read_frames", "-of", "csv=p=0", str(output)],
                           capture_output=True, text=True)
        return r.stdout.split() if r.returncode == 0 else None

    streams = wait_for(probe, 90, "the rendered file", interval=1)
    assert "video,1920,1080,100" in streams
    assert any(s.startswith("audio") for s in streams)
