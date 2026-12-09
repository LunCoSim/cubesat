# CubeSat twin

A [LunCoSim](https://github.com/LunCoSim/lunco-sim) digital twin of a 3U CubeSat
in a sun-synchronous orbit (about 550 km) around Earth: orbit, sun and eclipse,
power and telemetry.

**Status: work in progress.** The plan is on the LunCo board, task "Create a demo
twin of a CubeSat orbiting Earth".

| Part | State |
|---|---|
| 3U spacecraft (`sim/components/cubesat_3u.usda`) | done, looks not checked yet |
| Scene with Earth, Sun and CubeSat (`sim/scenes/cubesat_leo.usda`) | renders: Earth from 550 km, and a close-up camera on the CubeSat; the CubeSat flies the core's two-body orbit for now |
| Orbit in Modelica, two-body plus J2, with an eclipse flag (`sim/models/CubeSatOrbit.mo`) | parses; not yet run in LunCoSim or connected to the scene |
| Power, attitude, ground contact, telemetry, tutorial, tests | not started |

## Run it in LunCoSim

1. Install a LunCoSim [nightly build](https://github.com/LunCoSim/lunco-sim-updates/releases).
2. Clone this repository:

       git clone https://github.com/LunCoSim/cubesat.git

3. In LunCoSim choose **File -> Open Folder/Twin...** and select the `cubesat`
   folder. The default scene `sim/scenes/cubesat_leo.usda` opens.

From a LunCoSim source checkout, run the built binary with the Twin's scene
(no rebuild needed):

    cd <lunco-sim checkout>
    LUNCO_ASSET_ROOT=$PWD/assets ./target/release/luncosim \
      --scene /full/path/to/cubesat/sim/scenes/cubesat_leo.usda

Headless, with the HTTP API on port 4101 (for tests and telemetry):

    LUNCO_ASSET_ROOT=$PWD/assets ./target/release/luncosim --no-ui --api 4101 \
      --scene /full/path/to/cubesat/sim/scenes/cubesat_leo.usda

Check that the files parse, without a window:

    luncosim --validate sim/components/cubesat_3u.usda sim/scenes/cubesat_leo.usda sim/models/CubeSatOrbit.mo

## What you see

The scene opens on Earth seen from 550 km. To see the CubeSat, open the camera
selector at the top right of the View and choose **FollowCam**: it rides on the
CubeSat, which is lit by the Sun, with its four panels and antenna.

The scene is anchored at 550 km above Earth (latitude 0, longitude 0) and starts at
noon UT (JD 2461396.0). A scene authored at midnight UT, or with no site anchor, shows
only a black screen, because there is no daylight at the anchor. Earth does not yet
appear behind the CubeSat in FollowCam.

## The orbit model

`sim/models/CubeSatOrbit.mo` is plain Modelica (no imports): position and
velocity in an Earth-centred inertial frame, two-body gravity plus the J2 term,
outputs for altitude, speed and eclipse (cylindrical shadow). Defaults: 550 km,
inclination 97.6 deg, circular. A throwaway reference integration of the same
equations gives a period of 5738 s (95.6 min) and 37% of the orbit in shadow when
the Sun lies in the orbit plane, the worst case. The right ascension of the node
and the Sun direction are placeholders until the scope task fixes the local
time of the ascending node.

The existing Modelica library
[zeta-plusplus/SpacecraftDynamics](https://github.com/zeta-plusplus/SpacecraftDynamics)
(MIT) was checked first: it is two-body only and built on the Modelica Standard
Library MultiBody, so it has no J2. Its files parse in LunCoSim, but I did not
run them.

## Layout

- `twin.toml`: the Twin manifest
- `sim/scenes/`: scenes
- `sim/components/`: the CubeSat and its parts
- `sim/models/`: Modelica models
- `sim/tests/`: Rhai tests (none yet)

## License

MIT, see `LICENSE`.
