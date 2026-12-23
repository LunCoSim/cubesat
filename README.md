# CubeSat twin

Fly a small satellite around the Earth on your own computer, and see how its
orbit, power, temperature, camera and radio depend on each other.

![The CubeSat over Antarctica, sending data to the Troll ground station](media/cubesat.jpg)

## Install and open

You need two things: the LunCoSim program and this folder.

1. **Download LunCoSim.** Open the
   [LunCoSim downloads page](https://github.com/LunCoSim/lunco-sim-updates#readme)
   and take the newest file for your computer:

   | Your computer | File | What to do with it |
   |---|---|---|
   | Windows | `LunCoSim-Windows-x86_64.msi` | Open it. If Windows says "Windows protected your PC", choose **More info**, then **Run anyway**: the test builds are not signed. |
   | Mac with an Apple chip (M1 or newer) | `LunCoSim-macOS-Apple-Silicon.pkg` | Open it and follow the installer. |
   | Mac with an Intel chip | `LunCoSim-macOS-Intel.pkg` | Open it and follow the installer. |
   | Linux | `LunCoSim-Linux-x86_64.AppImage` | Make it executable: `chmod +x LunCoSim-Linux-x86_64.AppImage`. Then open it. |

2. **Download this twin.** On <https://github.com/LunCoSim/cubesat> choose
   **Code**, then **Download ZIP**, and unpack the ZIP file. If you use git:
   `git clone https://github.com/LunCoSim/cubesat.git`.

3. **Open the twin.** Start LunCoSim, choose **File > Open Folder/Twin...** and
   pick the unpacked folder, the one with `twin.toml` in it. The clock starts
   when everything is loaded.

**It does not start, or parts are missing?** Your LunCoSim is older than this
twin. Nightly builds from before 23 December 2026 are too old: install the
newest one.

**First steps.** Choose **Scenarios > Tutorials > CubeSat > First orbit** for a
lesson of about 8 minutes. Or press **Whole Earth** on the right to see the
orbit, and **1000x** to watch a day pass in a minute and a half.

![The whole Earth, with the orbit and the link to a ground station](media/whole_earth.jpg)

## What you see

The camera flies with the CubeSat, with Earth below. Drag to look around it,
scroll to zoom. The blue line is the CubeSat's orbit, lighter ahead of it. The
red, green and blue arrows are its X, Y and Z axes: the solar panels face +Y,
the camera looks along -Y.

**Attitude.** The CubeSat starts in nadir pointing, the usual mode of an Earth
observation satellite: the camera (-Y) looks straight down and X stays on the
orbit normal, so the CubeSat turns about X once per orbit (0.063 deg/s) and
keeps the same face to Earth. "Panels to Sun" turns the panels' normal (+Y) to
the Sun for the most power, the mode a CubeSat uses to charge. The guidance
program only says where to point, in every simulation step; the attitude model's
reaction wheels turn the body there, at 2 deg/s at most, and the Body follows the model.

**CubeSat panel** (right): UTC, mission time, orbit number, time rate, how
much orbit time a step covers, the views, the attitude modes, the photo interval, photos this orbit and in all,
and the power: light, the Sun's angle to the panels' normal, solar power,
power used, the battery, its voltage and current, its lowest value
so far and a 20-minute chart with the 20 % limit. Turn the wheel at the right
edge of a chart to see the last few orbits, drag to move back in time, and
double-click to see all of it again.

| Button | Effect |
|---|---|
| 1x ... 1000x | speed of the orbit; it starts at 16x, one orbit in 6 minutes; at 1000x one orbit takes 6 s |
| CubeSat / Whole Earth | fly with the CubeSat, or look at the whole Earth from about 42 000 km up: drag to turn, scroll to zoom; the CubeSat is the ringed dot on its orbit |
| Camera to Earth / Panels to Sun | nadir pointing, or the panels to the Sun |
| 5 s / 10 s / 30 s / 60 s | time between photos on the day side; at 5 s the payload makes four times what the stations can take |

**Payload** (left): one photo's size from the sensor and
compressed, its processing in operations, processor time and energy; the
processor's load; the data budget: data made per day, what the three stations
can take per day, the downlink rate that needs, the time with a station in
view, data on board and on the ground, and data lost to a full store.

**Orbit** (left), from `CubeSatOrbitInfo.mo`:

| Group | Values |
|---|---|
| Position | altitude, inertial speed, latitude and longitude under the CubeSat, a chart of the latitude (the ground track's swing between the poles) |
| Elements | osculating semi-major axis, eccentricity, inclination, RAAN, true anomaly and the argument of latitude u (the angle from the ascending node, the useful one for a near-circular orbit) |
| Orbit and Sun | period, perigee and apogee heights, LTDN (mean local solar time at the descending node, how sun-synchronous orbits are quoted), beta angle (the Sun above the orbit plane) and the minutes of eclipse per orbit |
| Drag | orbit decay per day and the lifetime it gives, at mean solar activity |

GMAT and FreeFlyer report the same kinds of quantities. Unlike them, the twin has
no 2D ground track map, no camera footprint and no list of passes.

**Stations** (left), with thermal and attitude: elevation and link rate at
Svalbard, Troll and Inuvik, the pass under way (station and m:ss) or the length
of the last one, the data sent in it, passes so far, the rate in use and the radio's power; the
solar array, structure and battery temperatures and the heater; pointing error,
turn rate, wheel momentum and the wheels' and coils' power; charge cycles and
capacity left.

**Systems view** (the Systems button at the top right): the subsystem diagram.
Open the CubeSat and pick the named view "CubeSat subsystems": orbit, attitude,
power, payload, thermal, the three stations and the radio, with every
connection between them as the scene wires it.

With nadir pointing the panels face away from Earth, so the power follows the
Sun's angle: watch the battery chart. Turn the panels to the Sun and they give
about 40 W, over 50 W while they are still cold from the eclipse. In Earth's shadow the power is zero and the battery carries the
loads.

## The orbit

Semi-major axis 6928 km (550 km above the equator), inclination 97.6 deg, which
keeps the orbit plane turning with the Sun. The node is at 67.5 deg on 21
December 2026, so the CubeSat crosses the equator at 10:30 local time going south
and at 22:30 going north. Each orbit of 96 minutes has about 34 minutes of shadow.
The Modelica model `LunCo.Orbits.SecularOrbit` from LunCoSim's library computes
it: two-body motion plus the secular drift from J2, which turns the node about
1 deg a day, with the Sun. It is analytic, so it is exact at any time rate.

## Pointing

`CubeSatAttitude.mo`. Inertia 0.055 / 0.030 / 0.055 kg m2 (4 kg, panels
deployed). Three reaction wheels on the body axes, 2 mN m and 20 mN m s each
(about 8000 rpm at full momentum). The controller is a rate-limited quaternion
feedback loop (Wie, *Space Vehicle Dynamics and Control*, ch. 7): the rotation
error asks for a body rate, at most 2 deg/s, and the rate error asks for a
torque, with the gyroscopic term cancelled; the torque is scaled down to the
wheels' limit, and a full wheel cannot push further. Magnetorquers pull the
stored momentum out (5 uN m at most). Gravity gradient acts on the body. Wheel
power: 0.18 W idle each, plus torque times wheel speed over a 60 % efficient
motor. In nadir pointing the goal turns once an orbit and the loop would lag it
by rate / gain, 0.2 deg; the guidance aims ahead by that much, so the camera
stays within 0.1 deg up to 1000x. In Sun pointing the goal stands still.
The panel's pointing error is the angle to that goal, so it still shows the lag.

Left out: sensor noise and the estimator (attitude is known exactly), the
magnetic field's direction (the coils can torque along any axis here),
aerodynamic and solar torques (below 1e-8 N m at 550 km).

## Power

`CubeSatPower.mo`. Four panels of 0.136 m2, 85 % covered by triple-junction
cells of 29.5 % at 28 degC, losing 0.24 % a kelvin; cover glass and wiring
keep 93 %. Sunlight, the part of the Sun Earth does not hide, and the light
Earth reflects onto the cells when they see it. A peak power tracker (94 %)
feeds the bus; converters (90 %) feed the loads. Battery: two 18650 Li-ion
cells in series, 2.9 Ah, open-circuit voltage from the charge, internal
resistance rising in the cold, charged at 1.45 A until 4.2 V a cell and then at
falling current. Loads: 4 W bus (flight computer, power board, receiver,
sensors), the payload's photos, the wheels and coils, the radio (6 W while
sending) and the battery heater. Below 20 % charge the payload and the radio
are shed, all of them at 15 %. Energy is counted in orbit time, so it is right
at every time rate.

**Self-shading.** The cells all lie in one plane, the top of the CubeSat. Only
the GNSS patch and the Sun sensor stand above it, both 5 mm tall. The body,
camera and antennas are behind the cells, so they shade only when the Sun is
behind the panels, when the cells give nothing anyway. A ray test over the
cells shows the parts above the plane shade them only with the Sun less than
15 deg above the plane. The worst case is 4 % of the cells with the Sun 2 deg
above the plane, where the cells give 3.5 % of their full power. That is at
most 0.15 % of full power, so the model leaves it out. Body-mounted cells or
tilted wings would need it.

**Health.** Ageing counts equivalent full cycles (charge in and out over twice
the capacity); the capacity falls 20 % over 5000 of them, faster above 25 degC.
A day is about four cycles and a few thousandths of a percent.

## Thermal

`CubeSatThermal.mo`, three nodes. The solar array (270 J/K) takes sunlight on
its cells (absorptance 0.91) and Earth's infrared and albedo on its back, and
radiates from both sides; the power it delivers leaves it. The structure (3200
J/K) takes the electronics' heat and radiates from its faces; the battery
(150 J/K) sits inside it with its own losses and a 1.5 W heater below 5 degC.
View factors to Earth follow the face's angle to nadir (within 0.03 of the
exact integral from 400 to 700 km). Over a day in nadir pointing: array -55 to
70 degC, structure 7 to 26 degC, battery 12 to 24 degC.

## Payload and data

`CubeSatPayload.mo`. A 2048 x 2048, four-band, 12-bit camera: 25.2 MB a photo.
Photos are taken every sample interval, only with the camera within 30 deg of
straight down and the Sun 10 deg or more above the ground below. The flight computer (2 G operations a second, dual Cortex-A9
class) corrects, screens for cloud and compresses each photo: 150 operations a
sample, 2.5 G operations, 1.26 s; half the photos are dropped as cloudy and the
rest stored at 3.5 : 1, 7.2 MB. Camera 6 W for 5 s plus 2.5 W while
processing: 33 J a photo. At one photo every 30 s that is about 1270 photos and
4.6 GB a day, an average downlink need of 420 kbit/s.

## How many photos fit

Flown for ten days at 1000x for each interval, from the scene's start state:

| A photo every | Photos an orbit | Made, GB a day | Stations can take, GB a day | Left on board after day 10, GB | Fullest, GB | Lowest battery |
|---|---|---|---|---|---|---|
| 18 s | 140 | 7.6 | 7.0 | 5.4 | 6.7 | 69 % |
| 19 s | 133 | 7.2 | 7.0 | 1.8 | 3.0 | 69 % |
| 20 s | 126 | 6.8 | 7.0 | 0.0 | 1.0 | 69 % |
| 21 s | 120 | 6.5 | 7.0 | 0.0 | 0.9 | 69 % |
| 22 s | 115 | 6.2 | 7.0 | 0.0 | 0.9 | 69 % |
| 25 s | 101 | 5.5 | 7.0 | 0.0 | 0.7 | 69 % |

"Left on board" is the lowest level of the last day. No run lost a photo in ten
days, but at 19 s and 18 s the store never empties again and fills up later.

- **The balance is at 19.6 s.** 20 s is the shortest whole number that works, with 2 % to spare.
- **25 s is the recommended interval**: the stations could take 28 % more than it makes.
  `CubeSat::StoreEmpties` checks that the store empties every day at 25 s.

What moves the balance:

| Change | Balance |
|---|---|
| 30 % of the photos dropped as cloudy, not 50 % | 27.4 s |
| 70 % dropped | 11.7 s |
| The first 60 s of every contact lost to set-up | 20.6 s |
| Without Inuvik | 26.9 s |
| Without Troll | 29.3 s |
| Without Svalbard | 30.9 s |

The three without a station were flown for five days; the cloud and set-up rows
are worked out from the flights. Fly such a study at 1000x or slower: coarse
steps lengthen the passes, and at 6000x the stations seem to take 5 % more, at
10 000x 10 % more.

## Ground link

Three real sites that serve polar orbits:

| Station | Place | Operator | Position from |
|---|---|---|---|
| SvalSat | Svalbard, 78.229 N 15.407 E | KSAT | [FCC filing](https://apps.fcc.gov/els/GetAtt.html?id=205261) |
| TrollSat | Antarctica, 72.012 S 2.535 E | KSAT | the same filing |
| Inuvik Satellite Station Facility | Canada, 68.318 N 133.549 W | shared by several, SSC among them | [SSC](https://sscspace.com/services/satellite-ground-stations/our-stations/inuvik-station/) |

They are references to LunCoSim's station library
(`lunco://structures/ground_stations/`), which owns their positions. Its link
kernel works out which of them see the CubeSat above 5 deg, and how far it is.
To add a station, reference another file under `/CubeSatLeo/GroundStations`:
the links, passes, radio and data budget then include it.

On the globe each one is a blue dot with its name, green while the station sees
the CubeSat. A green line joins the CubeSat and the station it sends to: the
nearest of those that see it. Settings, Communication lines, hides the line. The
antennas and rates in the model are typical values, not a quote from these
operators.

`CubeSatDownlink.mo` turns the distance to the nearest station in view into an
S-band link budget: 1 W through a 6.5 dBi patch on the camera side, free-space and
atmospheric loss, a 3.7 m dish (G/T 11 dB/K), QPSK rate 1/2 with 3 dB margin.
The radio picks the highest of its rates, 0.25 to 4 Mbit/s, the link supports.
The kernel takes Earth as a sphere, so a pass can start a few seconds off.

`CubeSatComms.mo`: the radio sends to that station while
there is data and the battery allows it; 8 GB of storage. Over a day: about 14
Svalbard, 12 Troll and 11 Inuvik passes, a station in view 20 % of the time,
and the three could take 6.9 GB, half again what the payload makes. With a photo
every 5 s the payload makes 27 GB a day, the store fills in hours and photos
are lost: the network, not the camera, sets how much the mission can return.

## Time

The time rate sets how fast the sky and the orbit move; the simulation itself
keeps real time, 60 steps a second. The CubeSat panel has 1x to 1000x, the Time
menu goes to 100 000x, and the line below the buttons says how much orbit time
one step then covers and whether that still shows an eclipse:

| Rate | One step | What it shows |
|---|---|---|
| 1x to 48x | up to 0.8 s | the Sun setting smoothly |
| to 480x | up to 8 s | an eclipse edge in a step or more |
| to 34 000x | up to 10 min | orbits, eclipses switch at once |
| to 100 000x | 28 min | days and seasons, not single orbits |

Energy, heat, photos and data of an orbit are the same at every rate up to
34 000x: within 2 % up to 1000x, 3 % at 3000x, 7 % at 10 000x, where one step
covers nearly three minutes and the shadow's edges get coarse, and 21 % at
34 000x, where ten steps make an orbit. The camera stays on Earth up to
100 000x, but there an orbit has fewer than four steps: use it for the orbit and
the seasons, not for budgets.

Above 6000x the attitude model runs at 6000x (`paceMax`): pointing settles
within one step anyway, and the solver cannot follow it any faster. Position is
exact at every rate; charge, heat and data are averages over a step.

## The lesson

**Scenarios > Tutorials > CubeSat > First orbit**, about 8 minutes: see the
orbit, speed up time, fly through the Earth's shadow, read what it costs the
battery, and take more photos than the stations can receive.

## Panels

The CubeSat panel on the right has the controls, time and power. The buttons at
the top left switch the readouts: Orbit, Payload, Stations. Everything fits a
1920 x 1080 screen.

# For developers

Each subsystem is a Modelica model, coupled in one scene and run in real time or
faster.

| Subsystem | Model | What it computes |
|---|---|---|
| Orbit | `LunCo.Orbits.SecularOrbit` (prim `CubeSat/Orbit`), `sim/models/CubeSatOrbitInfo.mo` | position and speed, two-body plus J2 drift; elements, LTDN, beta angle, eclipse, drag decay and lifetime |
| Pointing | `sim/models/CubeSatAttitude.mo` | rigid body, three reaction wheels, quaternion feedback control, magnetorquer unloading, gravity-gradient torque, wheel power |
| Power | `sim/models/CubeSatPower.mo` | solar array with albedo and temperature, peak power tracker, 2S Li-ion battery (voltage, current, CC/CV charging), every load, low-charge shedding |
| Thermal | `sim/models/CubeSatThermal.mo` | solar array, structure and battery temperatures from sunlight, albedo, Earth infrared and the electronics; battery heater |
| Payload | `sim/models/CubeSatPayload.mo` | photos on the day side; size, processing operations, processor time and energy per photo; processor load |
| Ground link | LunCoSim's link kernel and station library, `sim/models/CubeSatDownlink.mo`, `sim/models/CubeSatComms.mo` | which station sees the CubeSat, and how far it is; the S-band link budget; storage and the data budget |
| Health | `sim/models/CubeSatPower.mo` | equivalent charge cycles and capacity fade, faster when warm |

| Other parts | File |
|---|---|
| 3U spacecraft with four deployed panels | `sim/components/cubesat_3u.usda` |
| Scene: Earth, Sun, stars, the CubeSat and its models, wired together | `sim/scenes/cubesat_leo.usda` |
| Subsystem diagram (Systems view, named view "CubeSat subsystems") | `sim/scenes/cubesat_leo.lunco-view.toml` |
| Camera, buttons and panel texts | `sim/scripts/cubesat.rhai` |
| Guidance: where to point, in every simulation step | `sim/scripts/guidance.rhai` |
| Four panels: mission and power, payload and data, orbit, stations, thermal and attitude | `ui/` |
| Tests: the whole twin, run headless at 1000x, checked in Rhai | `sim/scenes/tests/`, `sim/scripts/tests/` |
| Skill: how to state what the model leaves out | `skills/mission-model-limits/SKILL.md` |
| Exercise: battery energy during one observation | `sim/models/CubeSatObservation.mo` |
| First orbit model, integrated two-body plus J2; kept for the workshop, not used by the scene | `sim/models/CubeSatOrbit.mo` |

## Run from the command line

From a LunCoSim source checkout, run the built binary with the Twin's scene
(no rebuild needed):

    cd <lunco-sim checkout>
    LUNCO_ASSET_ROOT=$PWD/assets ./target/release/luncosim \
      --scene /full/path/to/cubesat/sim/scenes/cubesat_leo.usda

Headless, with the HTTP API on port 4101 (for tests and telemetry):

    LUNCO_ASSET_ROOT=$PWD/assets ./target/release/luncosim --no-ui --api 4101 \
      --scene /full/path/to/cubesat/sim/scenes/cubesat_leo.usda

Check that the files parse, without a window:

    luncosim --validate sim/components/cubesat_3u.usda sim/scenes/cubesat_leo.usda sim/models/*.mo

## Tests

The tests need the LunCoSim nightly build of 23 December 2026, 01:55 UTC, or a
newer one. In older builds passes start and end up to two minutes off, and the
CubeSat turns when the speed changes.

`luncosim test-twin --twin .` runs the Twin's `[verification]` cases, each in
its own process, headless, most of them at 1000x. Each checks the models while they run
together in the twin, and names the value it saw:

- `CubeSat::MissionMatchesDesign` flies one day with the camera to Earth and a
  photo every 30 s: orbit elements, J2 drift, LTDN, eclipse and drag; the ground
  track moving 23.94 deg west every orbit as Earth turns; pointing
  error, turn rate and wheel momentum; battery charge, voltage and charge
  current; array, structure and battery temperatures; photo size, processing
  and energy; passes at each station; the data budget; charge cycles and
  capacity.
- `CubeSat::LimitsShowUp` uses the panel's actions as a user would: panels to
  the Sun for three orbits (more power, the antenna turned away, no photos while the
  camera points away from the ground), then a photo
  every 5 s for a day (the store fills and photos are lost, the battery holds).
- `CubeSat::TimeRates` checks the start epoch, speed and place, that the camera faces
  the Earth from the first step, that the orbit clock advances at the rate asked
  for from 1x to 100 000x, that the CubeSat flies as far along its orbit as that
  clock says while every model runs and the camera stays on Earth, and that a
  faster rate is refused. Then it presses the panel's speed buttons:
  the CubeSat may not turn by 0.1 deg when the speed changes.
- `CubeSat::RatesAgree` flies whole orbits at 60x, 300x, 1000x, 3000x,
  10 000x and 34 000x and compares each with the 60x one: solar energy, loads, energy in and
  out of the battery, shadow, temperatures, photos and data. At every rate the
  energy from the array must equal what is used and stored.
- `CubeSat::GroundLinks` works the geometry out on its own, on the WGS84
  ellipsoid: the CubeSat is drawn where the orbit model has it, and over half a
  day each link is up only above 5 deg and the radio sends only over a link.
- `CubeSat::WheelsKeepMomentum` flies the attitude model alone: bearing friction
  may not change the total momentum, so it falls only as fast as the
  magnetorquers take it out.
- `CubeSat::OrbitMatchesGmat` flies seven days next to the same orbit from NASA's
  GMAT, and on the first day also compares passes, Earth's shadow and Earth's
  turning. `CubeSat::TwoBodyMatchesGmat` does it without J2, where the two may
  differ by 1 m at most. Measured: 7 km apart after a day and 27 km after a week
  with J2; 124 km after a week against GMAT with all forces.
  `tools/gmat/README.md` has the results and the scripts.
- `CubeSat::StoreEmpties` flies four days with a photo every 25 s: the store must
  empty every day. Then two days at 18 s, where it must not, though no photo is
  lost yet.
- `CubeSat::FirstOrbitLesson` starts the lesson below, presses its buttons, one
  of them out of turn, and checks that every step waits for its own cause.

The mission's limits are SysML requirements in `requirements/cubesat.sysml`; the
tests read them from there. `BRIEF.md` lists them with the orbit and the modes.
Checks of the models themselves stay in the tests. The helpers both tests share
are in `tools/cubesat_checks.rhai`.

The scenes are also under Scenarios > Test Scenes.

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
- `Assets.toml`: the sharper Earth map (NASA Blue Marble, 8192 x 4096), which LunCoSim downloads and prepares when the twin opens
- `sim/scenes/`: scenes
- `sim/components/`: the CubeSat and its parts
- `sim/models/`: Modelica models
- `sim/scripts/`: the twin's Rhai program
- `AGENTS.md`: rules and commands for AI agents that work on this twin
- `BRIEF.md`, `requirements/`: the mission brief and its SysML requirements
- `tools/`: Rhai shared by the tests
- `ui/`: the panels on the screen
- `media/`: the pictures in this file
- `sim/tutorials/`: the lesson and its menu entry
- `sim/scenes/tests/`, `sim/scripts/tests/`: the verification scenes and their observers
- `skills/`: agent skills for this twin

## License

MIT, see `LICENSE`.
