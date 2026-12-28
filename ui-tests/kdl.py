"""Drive a real Kdenlive window: find controls through AT-SPI, act with real mouse and keyboard."""
import os
import re
import subprocess
import time
import xml.etree.ElementTree as ET
from pathlib import Path

import gi

gi.require_version("Atspi", "2.0")
from gi.repository import Atspi, GLib  # noqa: E402

OUT = Path(os.environ.get("UI_OUT", "."))
PREFIX = Path(__file__).resolve().parent.parent / "build/prefix"
SHOWING, SENSITIVE = Atspi.StateType.SHOWING, Atspi.StateType.SENSITIVE
Atspi.set_timeout(5000, 15000)


def slowness():
    """How much longer to wait when the server is busy with other work: 1 when idle, up to 5."""
    return min(5, max(1, 1.5 * os.getloadavg()[0] / os.cpu_count()))


def wait_for(check, timeout=15, what="condition", interval=0.2):
    """Poll until check() is truthy and return its value."""
    timeout = round(timeout * slowness())
    end = time.monotonic() + timeout
    while True:
        try:
            value = check()
        except GLib.Error:  # a control vanished while we were looking at it
            value = None
        if value:
            return value
        if time.monotonic() > end:
            raise AssertionError(f"timed out after {timeout}s waiting for {what}")
        time.sleep(interval)


def xdo(*args):
    subprocess.run(["xdotool", *map(str, args)], check=True, timeout=30)


class Control:
    def __init__(self, node):
        self.node = node

    name = property(lambda s: s.node.get_name() or "")
    role = property(lambda s: s.node.get_role_name())
    id = property(lambda s: s.node.get_accessible_id() or "")

    def state(self, state):
        return self.node.get_state_set().contains(state)

    @property
    def text(self):
        iface = self.node.get_text_iface()
        return Atspi.Text.get_text(iface, 0, -1) if iface else self.name

    @property
    def box(self):
        e = self.node.get_extents(Atspi.CoordType.SCREEN)
        return e.x, e.y, e.width, e.height

    def click(self, button=1, double=False):
        x, y, w, h = self.box
        assert w > 0 and h > 0, f"{self!r} has no size on screen"
        xdo("mousemove", x + w // 2, y + h // 2)
        time.sleep(0.1)
        xdo("click", *(["--repeat", 2, "--delay", 80] if double else []), button)
        time.sleep(0.2)

    def children(self):
        for i in range(self.node.get_child_count()):
            child = self.node.get_child_at_index(i)
            if child:
                yield Control(child)

    def walk(self, hidden=False):
        """All descendants; hidden branches (such as closed menus) are skipped unless asked for."""
        for child in self.children():
            try:
                if not hidden and not child.state(SHOWING):
                    continue
                yield child
                yield from child.walk(hidden)
            except GLib.Error:
                continue

    def find_all(self, name=None, role=None, id=None, hidden=False):
        def match(value, wanted):
            return wanted is None or (wanted.search(value) if isinstance(wanted, re.Pattern) else value == wanted)

        return [c for c in self.walk(hidden) if match(c.name, name) and match(c.role, role)
                and (id is None or c.id.endswith(id))]

    def find(self, name=None, role=None, id=None, timeout=15, hidden=False):
        what = f"{role or 'control'} {name or id!r}"
        return wait_for(lambda: self.find_all(name, role, id, hidden), timeout, what)[0]

    def __repr__(self):
        return f"<{self.role} {self.name!r}>"


class Kdenlive:
    def __init__(self, *args, env=None):
        self.log_path = OUT / "app.log"
        self.log = open(self.log_path, "a")
        self.proc = subprocess.Popen(["kdenlive", "--no-welcome", *map(str, args)],
                                     stdout=self.log, stderr=subprocess.STDOUT, env={**os.environ, **(env or {})})
        wait_for(self._app, 60, "Kdenlive to appear")
        self.window = wait_for(self._main_window, 60, "the main window")
        wid = wait_for(lambda: subprocess.run(
            ["xdotool", "search", "--onlyvisible", "--pid", str(self.proc.pid), "--name", "Kdenlive"],
            capture_output=True, text=True).stdout.split(), 20, "the X11 window")[-1]
        self.wid = wid
        xdo("windowmove", wid, 0, 0)
        xdo("windowsize", wid, 1916, 1050)
        self.focus()
        time.sleep(1.5)

    # --- finding things
    def _app(self):
        self.check_alive()
        desktop = Atspi.get_desktop(0)
        desktop.set_cache_mask(Atspi.Cache.NONE)
        for i in range(desktop.get_child_count()):
            app = desktop.get_child_at_index(i)
            try:
                if app and app.get_process_id() == self.proc.pid:
                    app.set_cache_mask(Atspi.Cache.NONE)  # we run no event loop, so caches would go stale
                    return Control(app)
            except GLib.Error:
                continue
        return None

    def _main_window(self):
        app = self._app()
        for c in app.children() if app else ():
            if "MainWindow" in c.id and c.state(SHOWING):
                return c
        return None

    def windows(self):
        return [c for c in self._app().children() if c.name != "Offscreen" and c.state(SHOWING)]

    def dialog(self, title, timeout=20):
        """A top-level window whose title contains the text (or matches the pattern)."""
        rx = title if isinstance(title, re.Pattern) else re.compile(re.escape(title))

        def look():
            tops = self.windows()
            nested = [c for c in self.window.children() if c.role in ("dialog", "frame", "alert") and c.state(SHOWING)]
            return next((c for c in tops + nested if "MainWindow#1" != c.id.rsplit(".", 1)[-1] and rx.search(c.name)), None)

        return wait_for(look, timeout, f"dialog {title!r}")

    def no_dialog(self, title, timeout=20):
        rx = title if isinstance(title, re.Pattern) else re.compile(re.escape(title))
        wait_for(lambda: not any(rx.search(w.name) for w in self.windows()), timeout, f"dialog {title!r} to close")

    # --- acting
    def focus(self):
        xdo("windowactivate", "--sync", self.wid)

    def key(self, *keys):
        for k in keys:
            xdo("key", "--clearmodifiers", k)
            time.sleep(0.25)

    def type(self, text):
        xdo("type", "--delay", 25, text)
        time.sleep(0.2)

    def menu(self, *path):
        """Open a menu with the mouse and click through it: app.menu("Media", "Add Media", "Add Color Clip…")"""
        bar = self.window.find(role="menu bar")
        bar.find(path[0], "menu item").click()
        for i, step in enumerate(path[1:], 1):
            item = wait_for(lambda: self._menu_item(step), 10, f"menu item {step!r}")
            assert item.state(SENSITIVE), f"menu item {step!r} is disabled"
            if i == len(path) - 1:
                item.click()
                break
            # A submenu opens on hover; clicking one that is already opening can close it again
            x, y, w, h = item.box
            xdo("mousemove", x + w // 2, y + h // 2)
            try:
                wait_for(lambda: self._menu_item(path[i + 1]), 3, "submenu")
            except AssertionError:
                item.click()
        time.sleep(0.3)

    def _menu_item(self, name):
        for item in Control(self.window.find(role="menu bar").node).find_all(name, "menu item"):
            if item.box[2] > 0:
                return item
        return None

    # --- observing
    @property
    def title(self):
        return self.window.name

    def wait_title(self, text, timeout=20):
        wait_for(lambda: text in self.title, timeout, f"window title to contain {text!r} (it is {self.title!r})")

    def bin_items(self):
        tree = next(c for c in self.window.find_all(role="tree"))
        return [c.name for c in tree.find_all(role="table cell") if c.name]

    def check_alive(self):
        code = self.proc.poll()
        assert code is None, f"Kdenlive exited unexpectedly with status {code}; see {self.log_path}"

    def screenshot(self, name):
        subprocess.run(["import", "-window", "root", str(OUT / f"{name}.png")], timeout=30)

    # --- projects
    def save_as(self, path):
        self.key("ctrl+shift+s")
        dialog = self.dialog(re.compile("Save"))
        self.fill_file_dialog(dialog, path)
        wait_for(lambda: Path(path).exists() and Path(path).stat().st_size, 20, f"{path} to be written")
        self.wait_title(Path(path).stem)
        return Project(path)

    def fill_file_dialog(self, dialog, path):
        """Works for both the KDE and the plain Qt file dialog."""
        field = wait_for(lambda: next((c for c in dialog.walk() if c.role == "text" and
                                       c.id.endswith(("KUrlComboBox.KLineEdit", "fileNameEdit"))), None),
                         15, "the file name field")
        field.click()
        self.key("ctrl+a")
        self.type(str(path))
        time.sleep(0.5)
        self.key("Return")

    # --- common steps
    def status(self):
        """Every message in the status bar, joined."""
        return " ".join(c.text for c in self.window.walk() if c.role == "label" and "StatusBarMessageLabel" in c.id)

    def wait_status(self, text, timeout=15):
        wait_for(lambda: text in self.status(), timeout, f"status bar to show {text!r}")

    def add_color_clip(self):
        before = len(self.bin_items())
        self.menu("Media", "Add Media", "Add Color Clip…")
        self.dialog("Color Clip").find("OK", "button").click()
        self.no_dialog("Color Clip")
        wait_for(lambda: len(self.bin_items()) > before, 15, "the colour clip in the bin")

    def import_file(self, path):
        self.menu("Media", "Add Media", "Add Clip or Folder…")
        dialog = wait_for(lambda: next((w for w in self.windows() if w.role == "dialog" or "Dialog" in w.id), None),
                          20, "the import dialog")
        self.fill_file_dialog(dialog, path)
        wait_for(lambda: Path(path).name in self.bin_items(), 30, f"{Path(path).name} in the bin")

    def open_bin_folder(self, name):
        """Click the arrow in front of the folder. (Double-clicking a folder offers to import into it.)"""
        x, y, w, h = self.window.find(name, "table cell").box
        xdo("mousemove", x - 8, y + h // 2)
        time.sleep(0.1)
        xdo("click", 1)
        time.sleep(0.5)

    def insert_in_timeline(self):
        """Insert the clip selected in the bin at the playhead."""
        self.focus()
        self.key("v")
        time.sleep(0.7)

    def focus_timeline(self):
        """Click an empty stretch of the timeline. (The Switch Monitor shortcut toggles, so it is not safe here.)"""
        x, y, w, h = self.window.find(id="TimelineTabs.qt_tabwidget_stackedwidget.TimelineWidget").box
        xdo("mousemove", x + w // 2, y + 90)
        time.sleep(0.1)
        xdo("click", 1)
        time.sleep(0.3)

    def position(self):
        return self.window.find(id="projectmonitor.Monitor.QToolBar.TimecodeDisplay").text

    def seek(self, seconds):
        """Move the playhead with the keyboard, checking that it arrives."""
        self.focus_timeline()
        for second in range(seconds + 1):
            self.key("shift+Right" if second else "ctrl+Home")
            wait_for(lambda: self.position() == f"00:00:{second:02}:00", 10, f"the playhead to reach {second} s")

    def tab(self, name):
        self.window.find(name, "page tab").click()

    def add_effect(self, name, nth=0):
        """Add the effect with this name to the selection. Some names exist twice (video and audio): nth picks one."""
        self.tab("Effects")
        search = wait_for(lambda: [c for c in self.window.find_all(role="text") if "ffect" in c.id], 10, "effect search")[0]
        search.click()
        self.key("ctrl+a")
        self.type(name)
        time.sleep(1)  # the list filters while typing
        wanted = re.compile("^" + re.escape(name), re.I)
        wait_for(lambda: len(self.window.find_all(wanted, "table cell")) > nth, 15, f"{name} in the effects list")
        self.window.find_all(wanted, "table cell")[nth].click(double=True)
        time.sleep(1)

    def quit(self):
        """Leave the way a user does. (A killed Kdenlive offers to reset its settings on the next start.)"""
        self.focus()
        self.key("ctrl+q")
        wait_for(lambda: self.proc.poll() is not None, 20, "Kdenlive to exit")
        assert self.proc.returncode == 0, f"exit status {self.proc.returncode}"

    def close(self):
        if self.proc.poll() is None:
            self.proc.kill()
            self.proc.wait(10)
        self.log.close()


class Project:
    """A saved .kdenlive file, read independently of Kdenlive."""

    def __init__(self, path):
        self.root = ET.parse(path).getroot()

    @staticmethod
    def prop(node, name):
        return next((p.text for p in node.findall("property") if p.get("name") == name), None)

    def services(self):
        return [self.prop(p, "mlt_service") for tag in ("producer", "chain") for p in self.root.iter(tag)]

    def timeline_clips(self):
        """Entries on timeline playlists (not the bin, and not the built-in black track)."""
        return [e for pl in self.root.iter("playlist") if pl.get("id") != "main_bin" for e in pl.findall("entry")]

    def effects(self):
        return [self.prop(f, "kdenlive_id") for e in self.timeline_clips() for f in e.findall("filter")]

    def all_effects(self):
        """Effects anywhere in the file, including those on sequences, tracks and bin clips."""
        return [i for i in (self.prop(f, "kdenlive_id") for f in self.root.iter("filter")) if i]
