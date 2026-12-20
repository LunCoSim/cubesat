# CubeSat twin

A [LunCoSim](https://github.com/LunCoSim/lunco-sim) digital twin of a 3U CubeSat
in a sun-synchronous orbit (about 550 km) around Earth: orbit, sun and eclipse,
power and telemetry.

| Part | File |
|---|---|
| 3U spacecraft with four deployed panels | `sim/components/cubesat_3u.usda` |
| Scene: Earth, Sun, stars, the CubeSat on its orbit | `sim/scenes/cubesat_leo.usda` |
| Solar power, loads and battery, in Modelica | `sim/models/CubeSatPower.mo` |
| Attitude, camera and buttons | `sim/scripts/cubesat.rhai` |
| Orbit in Modelica: `LunCo.Orbits.SecularOrbit` (two-body plus J2 drift) moves the CubeSat | `sim/scenes/cubesat_leo.usda`, prim `CubeSat/Orbit` |
| What a flight dynamics console shows, computed from the orbit, in Modelica | `sim/models/CubeSatOrbitInfo.mo` |
| Two panels: mission and power, orbit | `ui/` |
| Exercise: battery energy during one observation | `sim/models/CubeSatObservation.mo` |
| First orbit model, integrated two-body plus J2; kept for the workshop, not used by the scene | `sim/models/CubeSatOrbit.mo` |

Not started: ground contact, telemetry download, a tutorial and scene tests.

## Run it in LunCoSim

1. Install a LunCoSim [nightly build](https://github.com/LunCoSim/lunco-sim-updates/releases)
   made after 20 December 2026. The orbit line, the axes and the camera that
   flies with the CubeSat are newer than that.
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

    luncosim --validate sim/components/cubesat_3u.usda sim/scenes/cubesat_leo.usda sim/models/CubeSatOrbit.mo sim/models/CubeSatPower.mo sim/models/CubeSatOrbitInfo.mo

## What you see

The camera flies with the CubeSat, with Earth below. Drag to look around it,
scroll to zoom. The blue line is the CubeSat's orbit, lighter ahead of it. The
red, green and blue arrows are its X, Y and Z axes: the solar panels face +Y,
the camera looks along -Y.

**Attitude.** The CubeSat starts in nadir pointing, the usual mode of an Earth
observation satellite: the camera (-Y) looks straight down and X stays on the
orbit normal, so the CubeSat turns about X once per orbit (0.063 deg/s) and
keeps the same face to Earth. "Panels to Sun" turns the panels' normal (+Y) to
the Sun for the most power, the mode a CubeSat uses to charge. Turns between
the two go about one axis at 2 deg/s of orbit time at most, about what the
reaction wheels of a 3U CubeSat manage.

**Mission panel** (left): UTC, mission time, orbit number, time rate, the
views, the attitude modes and the power: light, the Sun's angle to the panels'
normal, solar power, power used, the readings taken this orbit and in all, the
battery, its lowest value so far and a 20-minute chart with the 20 % limit
(at 60x the chart holds about 12 orbits).

| Button | Effect |
|---|---|
| 1x ... 1000x | speed of the orbit; it starts at 16x, one orbit in 6 minutes; at 1000x one orbit takes 6 s |
| CubeSat / Whole Earth | fly with the CubeSat, or orbit Earth from 20 000 km: drag to turn, scroll to zoom; the CubeSat is the ringed dot on its orbit |
| Camera to Earth / Panels to Sun | nadir pointing, or the panels to the Sun |
| 5 s / 10 s / 30 s / 60 s | time between camera readings; each takes 6 W for 5 s, so the average load is 10 / 7 / 5 / 4.5 W |

**Orbit panel** (right), from `CubeSatOrbitInfo.mo`:

| Group | Values |
|---|---|
| Position | altitude, inertial speed, latitude and longitude under the CubeSat, a chart of the latitude (the ground track's swing between the poles) |
| Elements | osculating semi-major axis, eccentricity, inclination, RAAN, true anomaly and the argument of latitude u (the angle from the ascending node, the useful one for a near-circular orbit) |
| Orbit and Sun | period, perigee and apogee heights, LTDN (local time at the descending node, how sun-synchronous orbits are quoted), beta angle (the Sun above the orbit plane) and the minutes of eclipse per orbit |

These are the quantities flight dynamics tools (STK, GMAT, FreeFlyer, NASA
Eyes) put on screen first. Not yet shown: ground station passes (AOS/LOS,
elevation), the ground track on a map, attitude error and wheel speeds, data
storage and downlink.

With nadir pointing the panels face away from Earth, so the power follows the
Sun's angle: watch the battery chart. Turn the panels to the Sun and they give
their full 45 W. In Earth's shadow the power is zero and the battery carries the
loads.

## The orbit

Semi-major axis 6928 km (550 km above the equator), inclination 97.6 deg, which
keeps the orbit plane turning with the Sun. The node is at 67.5 deg on 21
December 2026, so the CubeSat crosses the equator at 10:30 local time going south
and at 22:30 going north. Each orbit of 96 minutes has about 34 minutes of shadow.
The Modelica model `LunCo.Orbits.SecularOrbit` from LunCoSim's library computes
it: two-body motion plus the secular drift from J2, which turns the node about
1 deg a day, with the Sun. It is analytic, so it is exact at any time rate.

## The power model

`CubeSatPower.mo` is plain Modelica. The panels have 0.136 m2 with 85 % covered
by cells of 28 % efficiency. Their power is proportional to the sunlight, the part of the Sun
that Earth does not cover and the cosine of the angle to the Sun. The electronics
use 4 W all the time and the camera 6 W for 5 s per reading; a reading every 30 s,
the start value, is 5 W on average. The panel's buttons set the interval through
the model's input `sample_interval_s`.
The battery stores 20 Wh and charges with at most 10 W. Energy is counted in orbit
time, so the battery is right at every time rate.

## The Modelica orbit model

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
- `sim/scripts/`: the twin's Rhai program
- `ui/`: the panel on the screen
- `sim/tests/`: Rhai tests (none yet)

## License

MIT, see `LICENSE`.
