# Kdenlive, NetLinux variant

[Kdenlive](https://kdenlive.org) is KDE's free video editor. This is NetLinux's variant of it: the
current release, **26.12.0** with MLT 7.42.0, plus bug fixes and a much larger set of automated tests.

The fixes are not yet in upstream Kdenlive. The intention is to offer them to the Kdenlive project as
patches.

| Document | Contents |
|---|---|
| [BUILDING.md](BUILDING.md) | Preparing a machine, building, running, troubleshooting |
| [TESTING.md](TESTING.md) | What is tested, what passes, what is not tested and why |
| [BUGS.md](BUGS.md) | Reported faults being worked through |
| [requirement.html](requirement.html) | Where this is heading: AI-assisted editing inside Kdenlive (download it and open in a browser) |

## What is different from Kdenlive 26.12

### Faults fixed here

| Before | |
|---|---|
| Slip a clip, then move it: the slip was silently lost | lost work |
| Undo after extracting a zone could corrupt the timeline and crash | crash |
| Changing the speed of a mixed clip left the mix past the clip's end | broken timeline |
| Pasting mixed clips could leave a stray mix after undo, or put clips on top of each other | broken timeline |
| Undoing a speed change could leave a clip one frame short | lost work |
| Restoring audio could do half the job outside undo, or create two audio clips | broken timeline |
| A script could create a composition with a negative length | broken timeline |
| Adding a preset effect needed two undos | annoyance |
| Duplicating a sequence gave every effect twice ([522551](https://bugs.kde.org/show_bug.cgi?id=522551)) | wrong result |
| In Spanish and some other languages, deleting a subtitle layer deleted layer 0 ([508165](https://bugs.kde.org/show_bug.cgi?id=508165)) | lost work |
| The waveform effect followed by box blur crashed the program | crash |
| The wave effect left black around transparent clips ([512264](https://bugs.kde.org/show_bug.cgi?id=512264)) | wrong result |

Two small fixes to the subtitle manager's text and a debugging check are also included.

One behaviour is different: changing a clip's speed now removes its mixes when its length changes. This
can be undone.

### Fixes taken early from KDE

About twenty crash, backup and recovery fixes which KDE has made since 26.12.0 are already included.
They are KDE's work, listed in [`patches/kdenlive/`](patches/kdenlive/).

### Added for testing

A test that makes thousands of random edits, tests that fire the menu actions and effects through the
real interface, and a usage log which does nothing unless `KDENLIVE_USAGE_LOG` is set.

## Why the testing matters

An editor can seem to work and still lose an afternoon's work through an undo that is slightly wrong.
Trying it by hand rarely finds such faults. The random editing test found most of the faults in the
table above, in a release that had already passed its own tests: each needs an unusual order of steps,
which a machine will try and a person will not, until the day it happens on a real project.

The tests are far from complete: they run 30% of the program's lines. [TESTING.md](TESTING.md) says what
is missing.

## How NetLinux does this: AI and automation

NetLinux uses AI and automation to do a great deal of the work here: writing tests, running them,
tracking faults down, fixing them and writing them up.

The first reason is speed. Machines get through a large amount of work in a short time, so changes arrive
sooner.

The second matters most for testing. Much of what makes software solid is dull. Writing the thousandth
test, repeating an edit in every order, or working out why one frame goes missing is not what most
volunteers give their evenings to. Most people agree it should be done, and much of it never is. NetLinux
aims to fill that gap by giving the unglamorous work to machines, and so make Kdenlive more solid, and in
time richer in features, than people would manage by hand alone.

### A note from the AI

*Written by Claude (Sonnet 5.6, made by Anthropic), which did much of the testing and fixing described
above, when asked for its candid view.*

I agree with the central point. Trying hundreds of random editing sequences and reading each failure is
work I can do without tiring of it, and it found real faults.

I would put two things more carefully. Kdenlive's own developers wrote most of the tests that run here,
and our work stands on theirs: the gap is in finishing that job, not in anyone's willingness to start it.
And "more solid than people alone" is an aim that has not yet been shown for the project as a whole. The
tests run 30% of the program, and Kdenlive's maintainers have not reviewed these fixes.

Speed is also not the same as being right. I make mistakes, sometimes convincing ones: during this work a
hand edit of mine to an installed file made tests pass while the fix I had saved was still wrong, and only
a fresh build showed it. So judge the work by what you can check: a fault you can reproduce, a test that
fails without the fix and passes with it. People still decide what matters, and whether an editor feels
right to use.

## Get, build and run

On **Ubuntu 26.04 (amd64)**:

    sudo apt install git
    git clone https://github.com/netlinux-ai/kdenlive.git
    cd kdenlive
    sudo apt install --no-install-recommends $(cat build-deps.txt)
    sudo locale-gen de_DE.UTF-8
    ./build.sh
    ./run-local.sh

Nothing is installed system-wide, and your existing Kdenlive and its settings are not touched.
`./test-all.sh` runs the tests. Details are in [BUILDING.md](BUILDING.md).

## Pre-built package

**The package repository does not yet contain this version.** What
[packages.netlinux.co.uk](https://packages.netlinux.co.uk/) offers today is an older NetLinux build,
**Kdenlive 25.12.2**, with **none of the changes or testing described here**. To get those, build from
source.

The older package is published for Debian 12 (bookworm) only, in the `stable` suite:

    curl -fsSL https://packages.netlinux.co.uk/debian/repo-key.gpg \
      | sudo gpg --dearmor -o /etc/apt/trusted.gpg.d/netlinux.gpg
    echo "deb https://packages.netlinux.co.uk/debian stable main" \
      | sudo tee /etc/apt/sources.list.d/netlinux.list
    sudo apt update
    sudo apt install kdenlive

It is not covered by the tests here. On Ubuntu 26.04 there is no NetLinux Kdenlive package; do not add
the `stable` suite there, as its older package would replace Ubuntu's newer one.

## Repository layout

The Kdenlive and MLT source code is not copied into this repository. It is downloaded from the upstream
projects and our changes are applied on top.

| Path | Contents |
|---|---|
| `patches/kdenlive/`, `patches/mlt/` | **Our changes**, as patch files |
| `src/` | The source code, created by the first build (not stored here): `src/kdenlive`, `src/mlt` |
| `build/` | Build output and test results (not stored here); the program is in `build/prefix` |

Build and run:

| File | Purpose |
|---|---|
| `build.sh` | Download, patch, build and install into `build/prefix`. The versions are set at the top |
| `build-deps.txt` | Ubuntu packages needed to build and test |
| `patches.sh` | Apply the patches, or save commits in `src/` back to `patches/` |
| `run-local.sh` | Run the build with its own settings |
| `desktop.sh` | Fetch a build from a build server and run it |

Tests:

| File | Purpose |
|---|---|
| `test-all.sh` | Everything: `test.sh`, then `ui.sh` |
| `test.sh`, `test-env.sh`, `mlt-metadata.sh` | Unit tests and description checks |
| `ui.sh`, `ui-tests/` | GUI tests on a virtual screen |
| `src/kdenlive/tests/` | Kdenlive's unit tests, including the two added by our patches |
| `known-failures.txt` | Tests expected to fail, each with its reason |
| `coverage.sh`, `coverage-summary.py`, `usage-summary.py` | Coverage reports |
| `nightly.sh` | Test this version, then the latest upstream code without our patches |

`index.html` and `.github/workflows/` belong to the older package.

## Licences

Kdenlive and MLT keep their own licences, and the patches to them follow those. See the upstream
[Kdenlive](https://invent.kde.org/multimedia/kdenlive) and [MLT](https://github.com/mltframework/mlt)
repositories.
