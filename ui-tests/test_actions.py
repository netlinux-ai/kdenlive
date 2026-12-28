"""Fire every safe menu action at a project with clips in it. Kdenlive must survive each one and stay usable."""
import itertools
import os
import subprocess
import time

import pytest

from kdl import OUT, xdo

# Left out: they leave the program, reach the network, record from hardware or end the session
SKIP = ("quit", "close", "exit", "newstuff", "get_new", "download", "donate", "help_", "report_bug", "switch_language",
        "fullscreen", "full_screen", "record", "capture", "transcode", "extract_audio", "speech", "whisper",
        "configure_application", "restart", "reset_config", "clear_cache", "open_glaxnimate", "edit_clip_with")
CHUNKS = 8   # each must finish within ui.sh's 600 s, instrumented build included
USAGE = os.environ.get("KDENLIVE_USAGE_LOG", str(OUT / "usage.tsv"))


def actions_in_log():
    with open(USAGE) as log:
        rows = (line.rstrip("\n").split("\t") for line in log)
        return sorted({r[2] for r in rows if r[:2] == ["have", "action"]})


def dbus(app, method, argument):
    subprocess.run(["dbus-send", "--session", f"--dest=org.kde.kdenlive-{app.proc.pid}", "--type=method_call",
                    "/kdenlive/MainWindow_1", f"org.kde.kdenlive.MainWindow.{method}", f"string:{argument}"],
                   check=True, timeout=30)
    time.sleep(0.3)


def trigger(app, name):
    dbus(app, "triggerAction", name)


def close_dialogs(app):
    """Press Escape until only the main window is left. False if something will not go away."""
    for _ in range(5):
        if len(app.windows()) <= 1:
            return True
        xdo("key", "Escape")
        time.sleep(0.3)
    return False


@pytest.mark.parametrize("chunk", range(CHUNKS))
def test_every_action(launch, media, tmp_path, chunk):
    starts = itertools.count()

    def start():
        # a clean profile each time: no crash recovery, no layout left over from the action which broke things
        profile = tmp_path / f"profile{next(starts)}"
        env = {f"XDG_{kind}_HOME": str(profile / kind.lower()) for kind in ("CONFIG", "DATA", "CACHE", "STATE")}
        app = launch(env={"KDENLIVE_USAGE_LOG": USAGE, **env})
        app.import_file(media)
        app.insert_in_timeline()
        app.insert_in_timeline()
        return app

    app = start()
    names = [n for n in actions_in_log() if not any(word in n.lower() for word in SKIP)][chunk::CHUNKS]
    assert names, "the usage log lists no actions"
    crashes, stuck = [], []
    for i, name in enumerate(names):
        print("action", name, flush=True)
        try:
            # so that actions on a clip have one to work on
            trigger(app, "select_timeline_clip")
            trigger(app, name)
            clear = close_dialogs(app)
        except Exception as error:  # the process died or stopped answering
            print("lost after", name, error, flush=True)
            clear = False
        if app.proc.poll() is not None:
            crashes.append(f"{name} (after {names[max(0, i - 3):i]})")
            app = start()
        elif not clear:
            stuck.append(name)
            app.proc.kill()
            app.proc.wait()
            app = start()
    print("stuck:", stuck, flush=True)
    assert not crashes, f"crashed on: {crashes}"
    assert len(stuck) <= 5, f"could not get back to the main window after: {stuck}"


@pytest.mark.parametrize("chunk", range(CHUNKS))
def test_every_effect(launch, media, tmp_path, chunk):
    """Apply each effect to a clip, which also builds its settings panel, then undo it."""
    starts = itertools.count()

    def start():
        profile = tmp_path / f"profile{next(starts)}"
        env = {f"XDG_{kind}_HOME": str(profile / kind.lower()) for kind in ("CONFIG", "DATA", "CACHE", "STATE")}
        app = launch(env={"KDENLIVE_USAGE_LOG": USAGE, **env})
        app.import_file(media)
        app.insert_in_timeline()
        return app

    app = start()
    with open(USAGE) as log:
        offered = sorted({line.split("\t")[2].strip() for line in log if line.startswith("have\teffect\t")})
    assert len(offered) > 200, "the usage log lists too few effects"
    crashes = []
    for name in offered[chunk::CHUNKS]:
        print("effect", name, flush=True)
        try:
            trigger(app, "select_timeline_clip")
            dbus(app, "addEffect", name)
            close_dialogs(app)
            trigger(app, "edit_undo")
        except Exception as error:
            print("lost after", name, error, flush=True)
        if app.proc.poll() is not None:
            crashes.append(name)
            app = start()
    assert not crashes, f"crashed on: {crashes}"
