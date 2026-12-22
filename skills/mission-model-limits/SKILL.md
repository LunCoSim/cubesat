---
name: mission-model-limits
description: >
  Find what a space mission model leaves out and state those limits with every
  result. Use when reporting a number from a mission simulation (battery margin,
  data downlinked, pass length, eclipse time), when asked "what does our model
  not include", before a review or a talk, or when choosing what to model next.
  Has a checklist of the usual gaps (orbit, environment, power, thermal,
  attitude, communications, ageing, geometry), how to check each one, and where
  this CubeSat twin stands.
---

# Limits of a mission model

A result without its limits is easy to over-trust. Give every number together
with what the model leaves out and how much that could change it.

## How to do it

1. **Name the result** and the question it answers (for example: "lowest
   battery over 12 orbits, reading every 5 s").
2. **Go through the checklist below.** For each area, say: modelled,
   simplified (how), or left out.
3. **Size each gap** with a quick bound, not a guess: a one-line formula, an
   OpenModelica run of the model with the effect added, or a geometric
   calculation. Example: self-shading is worth at most 0.15 % of full power for
   this layout (see the README).
4. **Sort the gaps** by how much they could move the result. A gap that can
   flip the conclusion (the battery crosses its limit) is first.
5. **Write the limits next to the result**, in the same place: slide, report,
   dashboard or task comment. Say what would close each important gap.
6. **Turn the important gaps into tasks**, one per gap, with acceptance
   criteria and a check that shows it works (a model check or a `test-twin`
   case).

## Checklist

| Area | Questions to ask | How to check |
|---|---|---|
| Orbit | Two-body only? J2? Drag (decay below ~500 km)? Sun and Moon? | Compare elements after days against SGP4 or a propagator with drag |
| Environment | Sun position accuracy? Eclipse as a cylinder or a cone (penumbra)? Earth albedo and infrared on the panels? | Eclipse length against a reference tool; albedo adds a few % at low beta |
| Power | Cell efficiency with temperature? Degradation? Battery voltage and charge efficiency? Load profile realistic? | Energy balance per orbit; worst case at the lowest-beta season |
| Thermal | Battery and electronics temperature? Heater power in the budget? | Lumped model per part; heater duty in the coldest orbit |
| Attitude | Rate limits? Wheel power and saturation? Pointing error? Sun-pointing vs mission pointing? | Slew time and energy; momentum over an orbit |
| Comms | Ground station visibility? Link budget (rate with range and elevation)? Storage limit? Scheduling of several stations? | Passes per day against a reference tool; data in vs data out per day |
| Geometry | Self-shading of panels? Antenna and camera field of view blocked? | Ray test on the CAD or the USD geometry |
| Ageing | Battery capacity fade with cycles and depth of discharge? Cell radiation damage? | Capacity after the mission lifetime's cycles |
| Operations | Safe mode, resets, missed passes, commanding delays? | Scenario with a fault and recovery |
| Numerics | Step size, integrator, time rate (does 1000x change the answer)? | Same run at two step sizes or two rates |

## Where this CubeSat twin stands

| Area | In the model | Left out |
|---|---|---|
| Orbit | Two-body plus J2 secular drift (`LunCo.Orbits.SecularOrbit`); drag decay and lifetime from an exponential atmosphere at mean solar activity (`CubeSatOrbitInfo.mo`) | Drag acting on the orbit itself, solar-cycle density, Sun and Moon, short-period J2 terms. Against GMAT with all forces: 7 km off after a day, 124 km after a week, almost all along the track (`tools/gmat/README.md`) |
| Environment | Sun from an almanac, penumbra (disc overlap), albedo and Earth infrared on the array and the structure | Seasonal albedo and infrared, the Sun's distance over the year |
| Power | Cells with temperature, albedo, peak power tracker and converters, 2S Li-ion with voltage, resistance, CC/CV charging and coulombic efficiency, every load, shedding (`CubeSatPower.mo`) | Converter efficiency with load, battery hysteresis |
| Thermal | Three nodes: array, structure, battery; heater (`CubeSatThermal.mo`) | Separate boards, conduction paths inside, the camera |
| Attitude | Rigid body, three wheels with torque and momentum limits, rate-limited quaternion control, magnetorquer unloading, gravity gradient, wheel power (`CubeSatAttitude.mo`) | Sensors and estimation, the magnetic field's direction, aerodynamic and solar torques; above 6000x the loop runs at 6000x, so wheel values there are indicative |
| Payload | Photo size, processing operations, processor time, energy, cloud screening and compression, images only on the day side with the camera within 30 deg of straight down (`CubeSatPayload.mo`) | Real cloud cover by region (always half the photos are dropped, so "no photo lost" means none lost to a full store), targets, image quality |
| Comms | Svalbard, Troll and Inuvik from the station library, visibility and range from the link kernel (spherical Earth, 5 deg mask), nearest station used, S-band link budget with adaptive rate, 8 GB storage, data budget (`CubeSatDownlink.mo`, `CubeSatComms.mo`) | Station booking and costs, set-up time before a pass (60 s each would cost about 6 % of the data), a store that fills over weeks (CS-010 is judged over one day), uplink, rain fade, handover gaps |
| Geometry | Checked: self-shading at most 0.15 % of full power | Not modelled (too small) |
| Ageing | Capacity fade with equivalent full cycles, faster when warm | Depth of discharge, calendar ageing, radiation on the cells |

Checks that keep this table honest: `luncosim test-twin --twin .`, which
runs the whole twin at 1000x and checks every model while they run together.

## A sentence to reuse

"[Result, with its conditions: e.g. the lowest battery over N orbits with a
reading every X s.] The model includes [the main effects]; it leaves out
[the gaps that matter], which could change the result by [the bound you
worked out]."

Fill it from a run you made, never from memory: the numbers move whenever a
model changes.
