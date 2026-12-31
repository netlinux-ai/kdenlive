# Building from source

How to get, build and run this variant of Kdenlive. Testing is described in [TESTING.md](TESTING.md).

## What it is built for

| | |
|---|---|
| System | **Ubuntu 26.04 LTS, amd64** |
| Kdenlive | 26.12.0 |
| MLT | 7.42.0 |
| Qt / KDE Frameworks | Qt 6 and KF6, as shipped by Ubuntu 26.04 |

That is the only target built and tested by these scripts. Other distributions and releases may work if
they provide the packages in `build-deps.txt`, but have not been tried. Windows and macOS are not supported.

The build installs into `build/prefix` inside the repository. Nothing is installed system-wide, and an
installed Kdenlive and its settings are left alone.

## Prepare the machine

Allow about 10 GB of disk for sources and build (another 11 GB for coverage). The build uses one job for
each 1.3 GB of free memory, up to one fewer than the number of cores.

Ubuntu's `universe` component must be enabled. Then:

    sudo apt update
    sudo apt install git
    git clone https://github.com/netlinux-ai/kdenlive.git
    cd kdenlive
    sudo apt install --no-install-recommends $(cat build-deps.txt)
    sudo locale-gen de_DE.UTF-8        # one MLT test needs it

`build-deps.txt` covers building and testing. Do not run the build or the tests as root.

The first build and first GUI test run need network access: they download Kdenlive from KDE, MLT from
GitHub, KDE's GUI test driver, and two Python packages.

## Build

    ./build.sh

The first run:

1. Clones MLT `v7.42.0` into `src/mlt` and Kdenlive `v26.12.0` into `src/kdenlive`.
2. Applies the changes in `patches/` as commits on a branch called `netlinux`.
3. Builds and installs both into `build/prefix`.

Later runs rebuild whatever has changed in `src/`.

| Option | Effect |
|---|---|
| `JOBS=4 ./build.sh` | Use this many parallel jobs |
| `COVERAGE=1` | Instrumented build; used by `coverage.sh` |
| `UPSTREAM=1` | Build the latest upstream code instead of our version; used by `nightly.sh`, in a separate copy |

`ccache` is used when installed, which makes rebuilds much faster.

## Run

    ./run-local.sh [files or options]

This runs the build with its own settings, data and cache under `build/profile`, so your normal Kdenlive
is not touched. To start again with clean settings, delete `build/profile`.

    ./run-local.sh --exec melt -query filters     # run another program in the same environment

## Building on one machine and running on another

This is how it is developed: build and test on a server, try it on a desktop. Keep the repository in
`/Data/kdenlive` on **both** machines, because the build records its own location. Both need the same
Ubuntu release. On the desktop:

    ./desktop.sh                 # fetch the latest build from the server and run it
    ./desktop.sh --build --test  # build and test there first

The server is reached with `ssh dev`; set `DEV=otherhost` to use another. The desktop also needs the
libraries the build links against: installing `build-deps.txt` there is the simple way.

## Changing the code

`src/` and `build/` are not stored in this repository. Our changes live as patch files in `patches/`.

1. Edit in `src/kdenlive` or `src/mlt`, on the `netlinux` branch.
2. `./build.sh` and `./test-all.sh`.
3. Commit in `src/`.
4. `./patches.sh save` to rewrite `patches/`.
5. Commit `patches/` in this repository.

`patches/kdenlive/from-upstream.txt` lists fixes taken unchanged from KDE. The numbered `.patch` files
are our own changes, and upstream fixes which had to be adapted.

**Contributors with push access:** end commit messages with `[skip ci]`. A push without it asks the
package server to start a build.

## Troubleshooting the build

| Symptom | Cause and remedy |
|---|---|
| `Another build or test run is active` | A build or test is already using `build/`. Wait for it |
| The compiler is killed, or the machine starts swapping | Too little memory: run `JOBS=1 ./build.sh` |
| CMake reports a missing package | Re-run the `apt install` line above; check that `universe` is enabled |
| **New patches do not appear after `git pull`** | Patches are applied only when `src/` is first cloned. Save any work of your own there, delete `src/kdenlive` and `src/mlt`, and build again |
| A patch fails to apply | `build.sh` stops and leaves `src/*.partial`; it is replaced on the next run. Check `KDENLIVE_VERSION` and `MLT_VERSION` in `build.sh` match the patches |
| Odd CMake errors after moving the repository or upgrading Ubuntu | Delete `build/kdenlive-build`, `build/mlt-build` and `build/prefix`, then build again |
| `Not built yet` from `run-local.sh` | Run `./build.sh` first |

## Troubleshooting when running

| Symptom | What to do |
|---|---|
| Behaviour depends on earlier sessions (layout, recovered files) | Delete `build/profile` |
| Missing effects | Check `frei0r-plugins` is installed. The tests deliberately hide LADSPA, LV2 and VST plugins; `run-local.sh` does not |
| A crash | Run `./run-local.sh 2>&1 \| tee run.log` and look at the last lines. See [TESTING.md](TESTING.md#known-faults-not-fixed) for known faults |
| `./desktop.sh` says the test build is still running | Close that copy of Kdenlive first |
| A GUI test fails | Look in `build/ui/<test>/`: `output.txt`, `app.log` and `failure.png` |

## The published packages

The `.deb` files on packages.netlinux.co.uk are **not** made by these scripts and are older; see the
[README](README.md#pre-built-package). The files under `.github/workflows/` belong to that older process.
