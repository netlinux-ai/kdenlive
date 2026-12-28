# Kdenlive for NetLinux: build, test and package

Kdenlive 26.12.0 and MLT 7.42.0 are built and tested on the **dev** server and tried out on a
desktop. Both machines run Ubuntu 26.04 and keep this repository in `/Data/kdenlive`, because that
path is compiled into the build.

| Where | Command | What it does |
|---|---|---|
| desktop | `./desktop.sh [--build] [--test]` | Optionally build and test on dev, then fetch the result and run it |
| desktop | `ui-tests/watch.sh [regex]` | Watch the GUI tests; with a regex, also start those tests |
| dev | `./build.sh` | Build `src/mlt` and `src/kdenlive` as they stand into `build/prefix` |
| dev | `./test-all.sh` | Everything below |
| dev | `./test.sh [regex]` | Kdenlive's unit tests, MLT's tests, XML and metadata validators |
| dev | `./ui.sh [regex]` | GUI tests: KDE's two and ours |
| dev | `./nightly.sh [release\|upstream]` | Build and test our release, then the latest upstream code without our patches |
| dev | `./patches.sh save` | Copy the commits on `src/*` into `patches/` |

First time on a new server: `sudo apt install --no-install-recommends $(cat build-deps.txt)` and
`sudo locale-gen de_DE.UTF-8` (one MLT test needs it).

Edit Kdenlive itself in `src/kdenlive` on dev (branch `netlinux`), commit there, then run `./patches.sh save`
and commit `patches/` here. `src/` and `build/` are not tracked; a fresh `src/` is rebuilt from `patches/`.
[BUGS.md](BUGS.md) lists the reported problems being worked through.

The unit tests include a random editing test (`tests/randomtest.cpp`, added by our patches): long sequences
of edits which must leave the timeline consistent and undo exactly. To try other sequences, run the binary
with `KDENLIVE_RANDOM_SEEDS=first:count`, e.g. through `./run-local.sh --exec`. It prints the seed and the
steps which led to a failure; add `KDENLIVE_RANDOM_TRACE=1` to see the timeline before and after each step.

## GUI tests

Each test gets its own Xvnc screen, window manager, D-Bus and throwaway profile (`ui-tests/session.sh`),
so it cannot touch real settings and several can run at once. VNC listens only on a private socket.
Controls are found by name through the accessibility interface (AT-SPI) and used with real mouse
clicks and key presses. Results are checked in the saved project or rendered file where possible.

To add one, write a `test_*` function in `ui-tests/test_*.py` using the helpers in `ui-tests/kdl.py`:

    def test_delete_clip(app, tmp_path):
        app.add_color_clip()
        app.insert_in_timeline()
        app.focus_timeline()
        app.key("ctrl+a", "Delete")
        assert app.save_as(tmp_path / "deleted.kdenlive").timeline_clips() == []

After a failure look in `build/ui/<test>/`: `failure.png`, `output.txt` and `app.log`.

`known-failures.txt` lists failures that are understood and accepted for now. They still run, are
reported as KNOWN, and the run points out any that start passing.

Not covered: LV2/LADSPA/VST plugins (left out so results do not depend on the machine), GPU
rendering and real audio output.

## Code coverage
`./coverage.sh` on dev measures how much of Kdenlive's C++ the tests run, separately for the unit and GUI tests.
It builds its own instrumented copy (about 11 GB in `build/coverage`), so the normal build is left alone.
Reports are in `build/coverage/report`; `functions.txt` lists what never ran. QML and MLT are not measured.
It also reports usage coverage: the menu actions, effects and compositions the GUI tests used (`unused.txt` for the
rest). Kdenlive logs these only when `KDENLIVE_USAGE_LOG` names a file, which also lets tests fire actions over D-Bus.
