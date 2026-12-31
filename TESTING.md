# Testing

How this variant of Kdenlive is tested, what passes and fails, and what is not tested.
For setting up the machine see [BUILDING.md](BUILDING.md).

## Why bother

A video editor can look fine and still lose work: an undo that does not quite undo, a clip that forgets
its trim when moved, a crash two hours into a project. These faults rarely show in a quick try.
The tests here make thousands of edits and check the result after each one, which is how the faults
listed in the [README](README.md#what-is-different-from-kdenlive-2612) were found.

## Running the tests

    ./test-all.sh            # unit tests, then GUI tests
    ./test.sh [name-regex]   # unit tests only, e.g. ./test.sh random
    ./ui.sh [name-regex]     # GUI tests only, e.g. ./ui.sh every_effect
    ./coverage.sh            # separate instrumented build, then all tests

Build first with `./build.sh`. No physical display is needed. `coverage.sh` takes no options and starts
a full run whatever you pass it; its build needs about 11 GB.

## Current results

Last full run: Kdenlive 26.12.0 with our patches, Ubuntu 26.04, 28 December 2026.

| Set | Passed | Known failures | Total |
|---|---|---|---|
| Unit tests | 262 | 1 | 263 |
| GUI tests | 43 | 1 | 44 |

### Known failures

Listed in `known-failures.txt`. They still run, and are reported as `KNOWN`. If one starts passing the
run says so, and its line should be removed.

| Test | Why it fails |
|---|---|
| `titlertest` | Pixel comparison of outlined and shadowed titles. Fails on a different case on each machine; fonts suspected, not confirmed |
| `upstream-insertclip` | KDE's GUI test reads the wrong status bar label in 26.12.0. `test_insert_and_select_clips` covers the same behaviour |
| `metadata:timer`, `metadata:telecide` | Faulty filter descriptions in MLT 7.42.0. They are excused inside the `metadata-filters` test, which therefore passes |

## The tests

### Unit tests: `./test.sh`

| Set | Number | From | What it checks |
|---|---|---|---|
| Kdenlive unit tests | 43 | KDE, plus two of ours | The editing model, project files, effects and more (below) |
| MLT unit tests | 18 | MLT | The media engine's classes and modules |
| MLT description files | 196 | MLT | Each filter and producer description matches MLT's schema |
| MLT runtime descriptions | 5 | ours | The descriptions MLT gives while running (filters, transitions, producers, links, consumers) |
| XML validation | 1 | KDE | Kdenlive's effect and data files |

Kdenlive's unit tests, by subject:

| Subject | Tests |
|---|---|
| Timeline editing | `modeltest`, `trimmingtest`, `movetest`, `groupstest`, `mixtest`, `compositiontest`, `spacertest`, `timewarptest`, `snaptest`, `hidetest`, `selectionstatetest`, `regressions` (includes past fuzzing finds) |
| Effects and keyframes | `effectstest`, `effectsgrouptest`, `keyframetest`, `gradienteditwidgettest` |
| Project bin and files | `bintest`, `documenttest`, `filetest`, `nestingtest`, `sequencetest`, `replacetest`, `projectpathstest`, `otiotest`, `treetest` |
| Subtitles, markers, titles | `subtitlestest`, `markertest`, `titlertest` |
| Preview and rendering | `timelinepreviewtest`, `timelinepreviewtestb`, `rendermodeltest`, `renderservertest` |
| Audio, scopes, utilities | `audiocorrelationtest`, `audiolevelstasktest`, `avcurvetest`, `ffttoolstest`, `colorscopestest`, `cachetest`, `dataqueuetest`, `utilstest`, `appstreamtest` |
| **Ours:** undo and redo | `editingtest`: editing operations undo and redo exactly; every composition and track effect can be added and undone; tests for faults we fixed |
| **Ours:** random editing | `randomtest` |

### The random editing test

`tests/randomtest.cpp` (added by our patches) builds a small timeline and performs a long random sequence
of edits. After each it checks that the timeline is consistent, that undo restores the previous state
exactly and redo the new one, and that the project survives saving and reopening.

It runs 32 fixed sequences as part of the unit tests. To try others:

    ./run-local.sh --exec env QT_QPA_PLATFORM=offscreen KDENLIVE_RANDOM_SEEDS=1:800 \
        build/kdenlive-build/bin/randomtest

A failure prints the seed and the steps which led to it. Add `KDENLIVE_RANDOM_TRACE=1` to see the
timeline before and after each step. On 28 December 2026, 800 sequences of 150 operations all passed.

The reopening check is skipped where two clips start at the same point on one track (a known fault,
below), and effects of the wrong kind for their track are ignored.

### GUI tests: `./ui.sh`

Each test gets its own virtual screen (Xvnc), window manager, D-Bus and empty settings
(`ui-tests/session.sh`), so it cannot touch real settings. Controls are found through the accessibility
interface and used with real clicks and key presses. Results are checked in the saved project or
rendered file where possible.

| Test | Runs | What it does |
|---|---|---|
| `test_window.py`: `starts_with_empty_project`, `every_menu_opens`, `about_shows_version`, `layouts_switch`, `every_settings_page_opens`, `quits_cleanly` | 6 | The application starts, its menus, layouts and settings pages work, and it quits |
| `test_editing.py`: `insert_and_select_clips`, `import_media`, `undo_and_redo`, `cut_clip`, `delete_clip`, `add_effect`, `reopen_saved_project`, `playback_moves_playhead`, `render` | 9 | Basic editing from import to render |
| `test_reported_bugs.py`: reports 530967, 522551, 508165, 512264, and the waveform crash | 5 | Faults which have been fixed stay fixed |
| `test_actions.py`: `every_action` | 8 | Fires menu actions at a project with clips: Kdenlive must survive and stay usable |
| `test_actions.py`: `every_effect` | 8 | Applies each of the 355 offered effects to a clip, then undoes it |
| `test_filters.py`: `no_filter_crashes` | 6 | Renders MLT filters, alone and before a blur: none may crash |
| KDE's `changespeed`, `insertclip` | 2 | KDE's own GUI tests |

To watch them from another machine, see `ui-tests/watch.sh`.

The `every_action`, `every_effect` and filter tests look for **crashes and hangs**. They do not check
that each action or effect does the right thing.

To add a test, write a `test_*` function in `ui-tests/test_*.py` using the helpers in `ui-tests/kdl.py`:

    def test_delete_clip(app, tmp_path):
        app.add_color_clip()
        app.insert_in_timeline()
        app.focus_timeline()
        app.key("ctrl+a", "Delete")
        assert app.save_as(tmp_path / "deleted.kdenlive").timeline_clips() == []

## Coverage

Code coverage is how much of the program the tests actually run. Measured with `./coverage.sh` on
28 December 2026:

| | Unit | GUI | Together |
|---|---|---|---|
| Lines | 18.8% | 15.6% | **30.0%** (36,585 of 122,119) |
| Functions | | | **37.2%** |

Only Kdenlive's C++ is measured. Its interface code in QML, and MLT and FFmpeg underneath, are not.

"Covered" means a line ran, not that its result was checked.

Usage coverage is how much of what a person can do the GUI tests try:

| | Tried |
|---|---|
| Menu actions | 767 of 877 (87.5%) |
| Effects | 355 of 355 |
| Compositions | none of 95 through the GUI. A unit test adds and undoes every composition |

### By area

| Area | Lines | Covered |
|---|---|---|
| Timeline | 21,001 | 50.7% |
| Project bin | 14,961 | 34.9% |
| Dialogs | 13,061 | 7.4% |
| Effect and composition panels | 13,046 | 18.9% |
| Main window and core | 7,197 | 43.7% |
| Project handling | 7,017 | 14.7% |
| Title editor | 6,660 | 19.9% |
| Project documents | 6,205 | 26.3% |
| Monitors | 5,461 | 37.1% |
| Effects | 5,060 | 27.5% |
| Background jobs | 3,268 | 19.6% |
| Scopes | 2,790 | 29.2% |
| Widgets | 2,695 | 14.8% |
| MLT interface | 2,173 | 30.0% |
| Audio mixer | 2,161 | 61.8% |

## What is not tested, and why

70% of lines never run in any test. 160 of 385 source files are never entered. Mostly this is because
**the tests have not been written yet**, not because they cannot be.

### Not yet written

The largest gaps, by lines never run:

| File | Not run | What it is |
|---|---|---|
| `bin/bin.cpp` | 3,908 | Project bin operations |
| `timeline2/view/timelinecontroller.cpp` | 3,875 | What the timeline does in response to the interface; the unit tests work below it |
| `titler/titlewidget.cpp` | 3,042 | Title editor window |
| `doc/documentvalidator.cpp` | 2,006 | Upgrading old project files; needs a collection of old projects |
| `dialogs/renderwidget.cpp` | 1,973 | Render dialog |
| `mainwindow.cpp` | 1,889 | Main window |
| `dialogs/timeremap.cpp` | 1,549 | Time remapping |
| `dialogs/settings/kdenlivesettingsdialog.cpp` | 1,219 | Settings: pages are opened in a test, but changes are not made |
| `dialogs/textbasededit.cpp` | 1,139 | Editing by transcript |
| `project/dialogs/archivewidget.cpp` | 1,131 | Archiving a project |

Dialogs are the clearest example: the GUI sweep opens many and closes them with Escape, but does not fill
them in.

The random editing test does not yet reach subtitles, markers, project bin operations, multiple
sequences, time remapping or keyframed effects.

### Needs something the test machine does not have

| Area | Needs |
|---|---|
| Recording and capture | Cameras, capture cards, microphones |
| Jog shuttle | The device |
| Speech to text, object masks | Large Python models, downloaded on first use |
| Online resources, add-on downloads | Outside services, which would make results unreliable |
| Hardware encoding, GPU effects | A graphics card; tests use software rendering |
| Audio output | A sound device; what you hear is not checked |

### Left out on purpose

`every_action` skips actions that would leave the program, use the network, record, or change the test
session: quit and close, downloads, help links, language switching, full screen, recording, transcoding,
audio extraction, speech, settings and reset actions. The exact list is `SKIP` in
`ui-tests/test_actions.py`.

The filter test leaves out four filters which do crash MLT but which Kdenlive does not offer:
`sox.hilbert`, `sox.loudness`, `sox.vad` and `avfilter.blackdetect_vulkan`.

### Not covered at all

- Windows and macOS. Only Ubuntu 26.04 on amd64 is tested.
- The published `.deb` packages.
- KDE's fuzzing tools in `fuzzer/`.
- Long or very large projects, and performance.
- How things look: apart from title rendering, pictures on screen are saved on failure but not compared.

### Will it reach 100%?

That is not the aim. Error handling for failing disks or broken devices is costly to provoke. The useful
target is that **every operation a person or a script can perform on a project is run and its result
checked**. The next steps towards that are the bin, subtitles, markers and keyframes in the random test,
then the dialogs that change a project.

## Targets

| | Target | Now |
|---|---|---|
| Line coverage | 80% | 30.0% |
| Functionality covered | 80% | not yet measured |
| Tests passing | 95% or more | about 99% |

**Functionality** will be measured against a list of everything a user can do. An item counts only when a
test performs it and checks the result; firing it to see that nothing crashes does not count. That list
does not exist yet.

The same rule applies to line coverage: a new test should check something. Tests written only to run lines
raise the number and catch nothing.

| Stage | Lines | Main work |
|---|---|---|
| 1 | 50% | Dialogs, project bin, effect panels |
| 2 | 65% | Timeline interface, project handling, saving and old project files, titles |
| 3 | 80% | Error paths and awkward corners in every area |

The parts an AI would drive (timeline, bin, effects, subtitles, saving) come first within each stage.

## Known faults, not fixed

| Fault | Why |
|---|---|
| Where a mix covers the whole of its first clip, clip groups are lost on reopening | The project file names grouped clips by track and position; fixing it changes the file format |
| A disabled clip accepts an effect of the wrong kind for its track, which is then not saved | The effect could do nothing there |
| Extracting a zone on one track can move a grouped clip lying before the zone | The whole group moves together |

[BUGS.md](BUGS.md) follows the publicly reported faults being worked through.
