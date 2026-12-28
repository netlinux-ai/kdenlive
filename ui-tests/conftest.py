import subprocess
from pathlib import Path

import pytest

import kdl


@pytest.fixture
def launch():
    """Start Kdenlive (more than once if wanted); everything is closed at the end of the test."""
    apps = []

    def start(*args, env=None):
        apps.append(kdl.Kdenlive(*args, env=env))
        return apps[-1]

    yield start
    for app in apps:
        app.close()


@pytest.fixture
def app(launch):
    app = launch()
    yield app
    app.check_alive()  # a crash after the last assertion still counts


@pytest.fixture
def media(tmp_path):
    """A 4 second 1080p25 clip with a test picture and a tone, matching the default project profile."""
    path = tmp_path / "sample.mp4"
    subprocess.run(["ffmpeg", "-v", "error", "-f", "lavfi", "-i", "testsrc=size=1920x1080:rate=25:duration=4",
                    "-f", "lavfi", "-i", "sine=frequency=440:duration=4", "-pix_fmt", "yuv420p",
                    "-c:v", "libx264", "-preset", "ultrafast", "-c:a", "aac", str(path)], check=True)
    return path


@pytest.hookimpl(hookwrapper=True)
def pytest_runtest_makereport(item, call):
    """Take a picture of the screen the moment something fails."""
    report = (yield).get_result()
    if report.when == "call" and report.failed:
        subprocess.run(["import", "-window", "root", str(Path(kdl.OUT) / "failure.png")], timeout=30)
