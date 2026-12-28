# Reported problems we are working through

Source: the public trackers, read on 2026-12-28. bugs.kde.org had 877 open Kdenlive reports, 635 of them
not feature requests; KDE GitLab had 446 open issues, not all of them bugs. Numbers below are bugs.kde.org reports.

How we work on one: reproduce it with a test on the unpatched version, fix it, see the test pass, run
`./patches.sh save`. A report that cannot be reproduced is noted here, not "fixed".

## Done: reproduced, fixed, test in `ui-tests/test_reported_bugs.py`

| Report | Problem | Fix |
|---|---|---|
| 530967, 530902, 530523 | Crash when cutting a clip that has a fade-out | KDE's, not in a release yet |
| 522551 | Duplicating a sequence gives the copy every effect twice | ours |
| 508165 | In Spanish and some other languages, deleting a subtitle layer deletes layer 0 | ours |
| 512264 | Wave effect leaves black around transparent clips | ours (MLT) |

`patches/kdenlive/from-upstream.txt` lists the other crash and recovery fixes taken from KDE. They have
no reproduction of their own here yet.

## Next: clear steps, and no KDE merge request seen on 2026-12-28

| Report | Problem | Notes |
|---|---|---|
| 530957 | Subtitles in a nested sequence are invisible in the parent | A hand-made MLT project renders correctly; needs a real nested project |
| 522760 | Spacer tool does not work on a second sequence | |
| 529573 | "Remove All Spaces After Cursor" takes up to 30 minutes | Each gap moves every later clip. The reporter planned a merge request: check first |
| 522421 | Importing keyframes from the clipboard sets every value to 0 | |
| 526881 | Old proxy still used after the source file is replaced | |
| 507846 | Cannot move a subtitle to a newly made layer | |
| 501150 | "Render full color range" gives washed-out colours | Check what players expect first |
| 526403 | Slip on several files is not rendered | |
| 520411 | Rectangular Alpha Mask ignores its keyframes | Confirmed by a KDE triager |
| 509858 | Motion tracker ignores clip speed | Confirmed by a KDE triager |

## KDE has a merge request open: test theirs rather than write our own

530794, 530672, 530669, 530241, 530256, 529610, 526887, 523227, 520508, 517995

## Looked at and left alone

| Report | Why |
|---|---|
| 518724 | Slip moves keyframes with the footage: a design choice, not clearly a fault |
| 514149, 517591 | From the code these look already fixed in 26.12.0; not tested |

Windows and macOS reports are outside what we can test here.

## Found by our own tests, not yet looked into

On 2026-12-28 KDE's `changespeed` GUI test (`src/kdenlive/appiumtests/`) failed on a freshly installed
Ubuntu 26.04, with our patched release. It passes on dev, so a missing package or a dependence on dev's
setup is possible. Run `./ui.sh changespeed` to check on dev; the bare system was made by `test-kdenlive.sh`
in the `netlinux-ai/nightly-ci` repository.

## Found by the action sweep and filter check (2026-12-28)

| Problem | State |
|---|---|
| The `avfilter.waveform` effect followed by an RGB effect such as box blur segfaults Kdenlive. The fault is in FFmpeg 8.0.1: `ffmpeg -f lavfi -i testsrc -vf format=rgba,waveform -f null -` crashes on its own | Worked around in MLT (our patch 0002), test in `test_reported_bugs.py`. Worth reporting to FFmpeg/Ubuntu and MLT |
| `sox.hilbert`, `sox.loudness`, `sox.vad` abort, and `avfilter.blackdetect_vulkan` segfaults | Left: Kdenlive offers none of them. Anything which writes effects by name, such as an assistant, must keep to Kdenlive's list |
| `Escape` does not get back to the main window after `add_text_clip`, `load_layout2` or `manage_cache` | Not looked into; may be intended |
| Adding a preset effect such as "Secondary color correction" took two undos, the first doing nothing | Fixed (our patch), test in `editingtest.cpp`. Still in upstream on 2026-12-28: worth reporting |

## Found by random editing (2026-12-28)

`tests/randomtest.cpp` applies long random sequences of edits and checks that the timeline stays consistent,
that a refused edit changes nothing, that undo and redo give back what was there, and that the result
survives saving and reopening. All fixed by our
patches. None is reported upstream yet.

| Problem in 26.12.0 | Test |
|---|---|
| Slip a clip, then move it: the slip is silently lost, and undo does not bring it back | `editingtest.cpp` |
| Copy and paste of mixed clips: undoing the paste leaves the mix behind for clips which are gone | random |
| Changing the speed of a clip which has a mix leaves the mix past the end of the clip | `editingtest.cpp` |
| Undoing a speed change can leave a clip a frame shorter than it was | random |
| Extract a zone when a grouped clip has no room to move back: undo then corrupts the timeline and can crash | `editingtest.cpp` |
| Restore audio on a group with a silent clip leaves half the work done, outside the undo history | random |
| Restore audio on a disabled clip on an audio track makes a pair of two audio clips | random |
| The debug consistency check reports a mix on the top track as an unknown composition | random |
| A composition can be given a negative length | random |

Noticed on the way, not changed: extracting a zone on one track can move a grouped clip which lies *before*
the zone, because the whole group moves together.

Found the same way and left alone:

| Problem | Why left |
|---|---|
| A disabled clip accepts an effect of the wrong kind for its track (audio effect on video), which is then not saved | The effect could do nothing there |
| Where a mix covers the whole of its first clip, the two start on the same frame, and their groups are lost on reopening | The project file names grouped clips by track and position: fixing it changes the file format |
