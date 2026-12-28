"""The window itself: start-up, menus, layouts, settings, quitting."""
import re
import time

from kdl import wait_for

MENUS = ["File", "Edit", "View", "Media", "Sequence", "Tool", "Monitor", "Markers", "Settings", "Help"]


def test_starts_with_empty_project(app):
    assert app.title.startswith("Untitled")
    for panel in ("Project Bin", "Clip Monitor", "Project Monitor", "Effects"):
        app.window.find(panel, "page tab")
    assert app.bin_items() == ["Sequences"]


def test_every_menu_opens(app):
    bar = app.window.find(role="menu bar")
    for name in MENUS:
        bar.find(name, "menu item").click()
        shown = wait_for(lambda: [i for i in bar.find(name, "menu item").walk() if i.role == "menu item"], 5,
                         f"entries in the {name} menu")
        assert shown
        app.key("Escape")
        app.check_alive()


def test_about_shows_version(app):
    app.menu("Help", "About Kdenlive")
    about = app.dialog("About")
    assert any(re.search(r"\b\d\d\.\d\d\.\d+", c.name) for c in about.walk()), "no version in the About dialog"


def test_layouts_switch(app):
    def tabs():
        return sorted(t.name for t in app.window.find_all(role="page tab"))

    editing, seen = tabs(), set()
    for entry in ("Layout 1: Logging", "Layout 3: Audio", "Layout 4: Effects", "Layout 5: Color"):
        app.menu("View", "Load Layout", entry)
        time.sleep(1.5)
        app.check_alive()
        seen.add(tuple(tabs()))
    assert len(seen - {tuple(editing)}) >= 3, "the layouts all look the same"
    app.menu("View", "Load Layout", "Layout 2: Editing")
    wait_for(lambda: tabs() == editing, 10, "the Editing layout to come back")


def test_every_settings_page_opens(app):
    app.menu("Settings", "Configure Kdenlive…")
    dialog = app.dialog("Configure")
    pages = wait_for(lambda: [c for c in dialog.walk() if c.role in ("list item", "table cell") and c.name
                              and "KPageListView" in c.id or "KPageWidget" in c.id and c.role == "list item"], 10, "settings pages")
    assert len(pages) >= 8
    for page in pages:
        page.click()
        app.check_alive()
    dialog.find("Cancel", "button").click()
    app.no_dialog("Configure")


def test_quits_cleanly(launch):
    launch().quit()
